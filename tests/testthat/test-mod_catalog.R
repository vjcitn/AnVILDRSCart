# Headless shiny::testServer() tests for mod_catalog, exercised against
# the ADR 0005 in-process mock server so they need no Docker.

.skip_unless_mock_deps_available <- function() {
    testthat::skip_if_not_installed("plumber")
    testthat::skip_if_not_installed("callr")
}

test_that("mod_catalog probes the starterkit catalog and adds a leaf row directly", {
    .skip_unless_mock_deps_available()

    process <- start_mock_drs_server(port = 4612)
    withr::defer(stop_mock_drs_server(process))
    base_url <- "http://127.0.0.1:4612"

    added <- NULL
    on_add_to_cart <- function(object_or_row) {
        added <<- object_or_row
    }

    shiny::testServer(
        mod_catalog_server,
        args = list(
            backend = shiny::reactive("starterkit"),
            base_url = shiny::reactive(base_url),
            on_add_to_cart = on_add_to_cart,
            anvil_catalog = shiny::reactive(.ANVIL_SEED_CATALOG),
            columns = shiny::reactive(.DEFAULT_COLUMNS)
        ),
        {
            cat_df <- probed()
            expect_equal(nrow(cat_df), 2L)
            expect_equal(cat_df$is_bundle, c(FALSE, TRUE))

            # row 1 is the leaf phenopacket
            session$setInputs(catalog_table_rows_selected = 1)
            row <- selected_row()
            expect_false(row$is_bundle)

            session$setInputs(add_leaf_row = 1)
            expect_equal(added$id, cat_df$id[[1]])

            # row 2 is the bundle; selecting it exposes bundle_root() for
            # mod_bundle_picker_server, not an immediate add button
            session$setInputs(catalog_table_rows_selected = 2)
            expect_true(drs_is_bundle(bundle_root()))
        }
    )
})

test_that("mod_catalog adds an anvil row directly without probing", {
    added <- NULL
    on_add_to_cart <- function(object_or_row) {
        added <<- object_or_row
    }

    shiny::testServer(
        mod_catalog_server,
        args = list(
            backend = shiny::reactive("anvil"),
            base_url = shiny::reactive(NA_character_),
            on_add_to_cart = on_add_to_cart,
            anvil_catalog = shiny::reactive(.ANVIL_SEED_CATALOG),
            columns = shiny::reactive(.DEFAULT_COLUMNS)
        ),
        {
            cat_df <- probed()
            expect_true(is.data.frame(cat_df))
            expect_true("uri" %in% names(cat_df))

            session$setInputs(catalog_table_rows_selected = 1)
            session$setInputs(add_anvil_row = 1)
            expect_equal(added$uri, cat_df$uri[[1]])
        }
    )
})
