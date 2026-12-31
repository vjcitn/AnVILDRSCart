# Headless shiny::testServer() test for mod_checkout, exercised against
# the ADR 0005 in-process mock server so it needs no Docker.

.skip_unless_mock_deps_available <- function() {
    testthat::skip_if_not_installed("plumber")
    testthat::skip_if_not_installed("callr")
}

.phenopacket_id <- "1a570e4e-2489-4218-9333-f65549495872"

test_that("mod_checkout resolves cart items against the starterkit backend", {
    .skip_unless_mock_deps_available()

    process <- start_mock_drs_server(port = 4613)
    withr::defer(stop_mock_drs_server(process))
    base_url <- "http://127.0.0.1:4613"

    obj <- drs_get_object(.phenopacket_id, base_url)
    cart_df <- data.frame(
        id = obj$id, name = obj$name, size = obj$size,
        backend = "starterkit", uri = NA_character_,
        stringsAsFactors = FALSE
    )

    shiny::testServer(
        mod_checkout_server,
        args = list(
            cart_items = shiny::reactive(cart_df),
            backend = shiny::reactive("starterkit"),
            base_url = shiny::reactive(base_url)
        ),
        {
            session$setInputs(resolve = 1)
            df <- resolved()
            expect_equal(nrow(df), 1L)
            expect_equal(df$id, obj$id)
            expect_false(is.na(df$accessUrl))

            response <- httr::GET(df$accessUrl)
            expect_equal(httr::status_code(response), 200)

            # the copy-paste fallback (ADR 0004: AnVIL's kiosk browser
            # can't deliver a downloadHandler file) carries the same URL
            expect_match(output$url_text, df$accessUrl, fixed = TRUE)
            expect_match(output$url_text, obj$name, fixed = TRUE)
        }
    )
})

test_that("mod_checkout's url_text placeholder shows before resolving", {
    .skip_unless_mock_deps_available()

    process <- start_mock_drs_server(port = 4615)
    withr::defer(stop_mock_drs_server(process))
    base_url <- "http://127.0.0.1:4615"

    shiny::testServer(
        mod_checkout_server,
        args = list(
            cart_items = shiny::reactive(.EMPTY_CART),
            backend = shiny::reactive("starterkit"),
            base_url = shiny::reactive(base_url)
        ),
        {
            expect_match(output$url_text, "Resolve cart")
            expect_match(output$script_text, "Resolve cart")
        }
    )
})

test_that("mod_checkout's script holds the gcloud command for anvil items", {
    skip_if_not_installed("AnVILGCP")

    testthat::local_mocked_bindings(
        drs_hub = function(source) {
            tibble::tibble(
                drs = source, fileName = "anvil-file.bam", size = 999L,
                accessUrl = "https://storage.googleapis.com/mocked/signed-url",
                timeUpdated = "2026-01-01T00:00:00Z",
                timeCreated = "2026-01-01T00:00:00Z",
                bucket = "mocked-bucket", name = "path/to/anvil-file.bam"
            )
        },
        avworkspace_namespace = function(...) "mocked-billing-project",
        .package = "AnVILGCP"
    )

    cart_df <- data.frame(
        id = "drs://drs.anv0:v2_a", name = NA_character_, size = NA_real_,
        backend = "anvil", uri = "drs://drs.anv0:v2_a",
        stringsAsFactors = FALSE
    )

    shiny::testServer(
        mod_checkout_server,
        args = list(
            cart_items = shiny::reactive(cart_df),
            backend = shiny::reactive("anvil"),
            base_url = shiny::reactive(NA_character_)
        ),
        {
            session$setInputs(resolve = 1)
            df <- resolved()
            expect_equal(df$bucket, "mocked-bucket")

            expect_match(
                output$script_text,
                "--billing-project=\"$BILLING_PROJECT\" 'gs://mocked-bucket/path/to/anvil-file.bam' './anvil-file.bam'",
                fixed = TRUE
            )
            expect_match(output$script_text, "mocked-billing-project", fixed = TRUE)
            expect_no_match(output$url_text, "gcloud")
            expect_equal(
                readLines(output$download_script),
                strsplit(output$script_text, "\n")[[1]]
            )
        }
    )
})

test_that("mod_checkout falls back gracefully when resolution fails", {
    .skip_unless_mock_deps_available()

    process <- start_mock_drs_server(port = 4614)
    withr::defer(stop_mock_drs_server(process))
    base_url <- "http://127.0.0.1:4614"

    cart_df <- data.frame(
        id = "not-a-real-id", name = NA_character_, size = NA_real_,
        backend = "starterkit", uri = NA_character_,
        stringsAsFactors = FALSE
    )

    shiny::testServer(
        mod_checkout_server,
        args = list(
            cart_items = shiny::reactive(cart_df),
            backend = shiny::reactive("starterkit"),
            base_url = shiny::reactive(base_url)
        ),
        {
            session$setInputs(resolve = 1)
            df <- resolved()
            expect_equal(nrow(df), 1L)
            expect_true(is.na(df$accessUrl))
        }
    )
})
