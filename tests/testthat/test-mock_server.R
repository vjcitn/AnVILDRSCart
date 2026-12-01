# These tests exercise the in-process plumber mock (ADR 0005) instead of
# a real ga4gh-starter-kit-drs Docker container, so they run in
# environments where Docker is unavailable (e.g. inside an AnVIL
# interactive session).

.skip_unless_mock_deps_available <- function() {
    testthat::skip_if_not_installed("plumber")
    testthat::skip_if_not_installed("callr")
}

.phenopacket_id <- "1a570e4e-2489-4218-9333-f65549495872"
.bundle_id <- "b8cd0667-2c33-4c9f-967b-161b905932c9"

test_that("mock server resolves a leaf object end-to-end", {
    .skip_unless_mock_deps_available()

    process <- start_mock_drs_server(port = 4601)
    withr::defer(stop_mock_drs_server(process))
    base_url <- "http://127.0.0.1:4601"

    obj <- drs_get_object(.phenopacket_id, base_url)
    expect_equal(obj$name, "phenopackets.cao.1")
    expect_equal(obj$size, 4257)

    url <- drs_resolve_access(obj, base_url, type = "https")
    expect_match(url, "^http://127\\.0\\.0\\.1:4601/ga4gh/drs/v1/stream/")

    response <- httr::GET(url)
    expect_equal(httr::status_code(response), 200)
    expect_equal(length(httr::content(response, as = "raw")), 4257)

    # inline (non-ephemeral) access method is served as-is
    expect_equal(
        drs_resolve_access(obj, base_url, type = "s3"),
        "s3://ga4gh-demo-data/phenopackets/Cao-2018-FBN1-Patient_1.json"
    )
})

test_that("mock server mints a fresh access_id on every fetch", {
    .skip_unless_mock_deps_available()

    process <- start_mock_drs_server(port = 4602)
    withr::defer(stop_mock_drs_server(process))
    base_url <- "http://127.0.0.1:4602"

    get_https_access_id <- function() {
        obj <- drs_get_object(.phenopacket_id, base_url)
        obj$access_methods[obj$access_methods$type == "https", "access_id"]
    }

    expect_false(identical(get_https_access_id(), get_https_access_id()))
})

test_that("mock server reproduces the nested bundle tree and leaf content", {
    .skip_unless_mock_deps_available()

    process <- start_mock_drs_server(port = 4603)
    withr::defer(stop_mock_drs_server(process))
    base_url <- "http://127.0.0.1:4603"

    bundle <- drs_get_object(.bundle_id, base_url)
    expect_true(drs_is_bundle(bundle))

    families <- drs_bundle_contents(bundle)
    expect_equal(nrow(families), 4L)

    family <- drs_get_object(families$id[[1]], base_url)
    expect_true(drs_is_bundle(family))

    individuals <- drs_bundle_contents(family)
    leaf <- drs_get_object(individuals$id[[1]], base_url)
    expect_false(drs_is_bundle(leaf))

    result <- drs_resolve(leaf$id, base_url = base_url, backend = "starterkit")
    response <- httr::GET(result$accessUrl)
    expect_equal(httr::status_code(response), 200)
    expect_equal(length(httr::content(response, as = "raw")), leaf$size)
})

test_that("mock server 404s an unknown id and a reused access_id for the wrong object", {
    .skip_unless_mock_deps_available()

    process <- start_mock_drs_server(port = 4604)
    withr::defer(stop_mock_drs_server(process))
    base_url <- "http://127.0.0.1:4604"

    expect_error(drs_get_object("not-a-real-id", base_url), "status 404")

    obj <- drs_get_object(.phenopacket_id, base_url)
    access_id <- obj$access_methods[obj$access_methods$type == "https", "access_id"]

    expect_error(
        drs_get_access_url(.bundle_id, access_id, base_url),
        "status 404"
    )
})
