# These tests exercise the generic GA4GH DRS client against a locally
# running ga4gh-starter-kit-drs container, started with e.g.
#   docker run -d --rm --name starter-kit-drs -p 4500:4500 -p 4501:4501 \
#     ga4gh/ga4gh-starter-kit-drs:0.2.1
# Object ids below are taken from the GA4GH starter kit quickstart.

.base_url <- "http://localhost:4500"

.skip_unless_starterkit_running <- function() {
    reachable <- tryCatch(
        {
            httr::GET(paste0(.base_url, "/ga4gh/drs/v1/service-info"),
                httr::timeout(2))$status_code == 200
        },
        error = function(e) FALSE
    )
    if (!reachable) {
        testthat::skip(paste(
            "ga4gh-starter-kit-drs container not reachable at", .base_url
        ))
    }
}

# single object, access_methods include an https entry resolved via
# access_id, and an s3 entry with an inline access_url. NOTE: access_id is
# minted fresh on every GET /objects/{id} call (it is not a stable
# identifier), so tests always re-fetch the object rather than hardcoding
# an access_id.
.phenopacket_id <- "1a570e4e-2489-4218-9333-f65549495872"

# a bundle object (has 'contents', no 'access_methods')
.bundle_id <- "b8cd0667-2c33-4c9f-967b-161b905932c9"

test_that("drs_get_object retrieves metadata for a single object", {
    .skip_unless_starterkit_running()

    obj <- drs_get_object(.phenopacket_id, .base_url)

    expect_equal(obj$id, .phenopacket_id)
    expect_equal(obj$name, "phenopackets.cao.1")
    expect_equal(obj$size, 4257)
    expect_true(is.data.frame(obj$access_methods))
    expect_true("https" %in% obj$access_methods$type)
})

test_that("drs_get_object errors informatively on an unknown id", {
    .skip_unless_starterkit_running()

    expect_error(
        drs_get_object("not-a-real-id", .base_url),
        "status 404"
    )
})

test_that("drs_get_access_url resolves an access_id to a stream URL", {
    .skip_unless_starterkit_running()

    obj <- drs_get_object(.phenopacket_id, .base_url)
    https_row <- obj$access_methods[obj$access_methods$type == "https", ]
    url <- drs_get_access_url(
        .phenopacket_id, https_row$access_id[[1]], .base_url
    )

    expect_type(url, "character")
    expect_match(url, "^http://localhost:4500/ga4gh/drs/v1/stream/")

    response <- httr::GET(url)
    expect_equal(httr::status_code(response), 200)
})

test_that("drs_resolve_access prefers https and follows the access_id hop", {
    .skip_unless_starterkit_running()

    obj <- drs_get_object(.phenopacket_id, .base_url)
    url <- drs_resolve_access(obj, .base_url)

    expect_match(url, "^http://localhost:4500/ga4gh/drs/v1/stream/")
})

test_that("drs_resolve_access returns an inline access_url when present", {
    .skip_unless_starterkit_running()

    obj <- drs_get_object(.phenopacket_id, .base_url)
    url <- drs_resolve_access(obj, .base_url, type = "s3")

    expect_match(url, "^s3://")
})

test_that("drs_resolve_access errors informatively on a bundle", {
    .skip_unless_starterkit_running()

    obj <- drs_get_object(.bundle_id, .base_url)

    expect_error(drs_resolve_access(obj, .base_url), "is a bundle")
})

test_that("drs_is_bundle distinguishes bundles from leaf objects", {
    .skip_unless_starterkit_running()

    leaf <- drs_get_object(.phenopacket_id, .base_url)
    bundle <- drs_get_object(.bundle_id, .base_url)

    expect_false(drs_is_bundle(leaf))
    expect_true(drs_is_bundle(bundle))
})

test_that("drs_bundle_contents lists children with id, name, drs_uri", {
    .skip_unless_starterkit_running()

    bundle <- drs_get_object(.bundle_id, .base_url)
    children <- drs_bundle_contents(bundle)

    expect_s3_class(children, "tbl_df")
    expect_equal(nrow(children), 4L)
    expect_setequal(names(children), c("name", "id", "drs_uri"))
    expect_true(all(grepl("^drs://", children$drs_uri)))

    # each child is itself a resolvable object, probeable for metadata
    # before a download/add-to-cart decision -- note bundles can nest
    # (this starter-kit fixture's family-level children are themselves
    # bundles of per-individual phenopackets), so callers must recurse
    # on drs_is_bundle() rather than assume one flat level
    child <- drs_get_object(children$id[[1]], .base_url)
    expect_true(is.numeric(child$size))
    if (drs_is_bundle(child)) {
        grandchildren <- drs_bundle_contents(child)
        expect_gt(nrow(grandchildren), 0L)
    }
})

test_that("drs_bundle_contents errors on a non-bundle object", {
    .skip_unless_starterkit_running()

    leaf <- drs_get_object(.phenopacket_id, .base_url)

    expect_error(drs_bundle_contents(leaf), "no 'contents'")
})

test_that("drs_resolve end-to-end returns a consistent tibble for backend = 'starterkit'", {
    .skip_unless_starterkit_running()

    result <- drs_resolve(.phenopacket_id, base_url = .base_url, backend = "starterkit")

    expect_s3_class(result, "tbl_df")
    expect_equal(nrow(result), 1L)
    expect_setequal(
        names(result),
        c(
            "id", "name", "size", "accessUrl", "backend",
            "bucket", "gsName", "billingProject"
        )
    )
    expect_equal(result$backend, "starterkit")
    expect_true(is.na(result$bucket))
    expect_match(result$accessUrl, "^http://localhost:4500/ga4gh/drs/v1/stream/")
})

test_that("drs_resolve requires base_url for backend = 'starterkit'", {
    expect_error(
        drs_resolve(.phenopacket_id, backend = "starterkit"),
        "base_url"
    )
})

test_that("drs_resolve requires uri for backend = 'anvil'", {
    expect_error(
        drs_resolve(.phenopacket_id, backend = "anvil"),
        "uri"
    )
})

test_that("drs_resolve dispatches to AnVILGCP::drs_hub() for backend = 'anvil'", {
    skip_if_not_installed("AnVILGCP")

    test_uri <- "drs://drs.anv0:v2_b3b815c7-b012-37b8-9866-1cb44b597924"
    captured_source <- NULL

    testthat::local_mocked_bindings(
        drs_hub = function(source) {
            captured_source <<- source
            tibble::tibble(
                drs = source,
                fileName = "mocked-file.json",
                size = 12345L,
                accessUrl = "https://storage.googleapis.com/mocked/signed-url",
                timeUpdated = "2026-01-01T00:00:00Z",
                timeCreated = "2026-01-01T00:00:00Z",
                bucket = "mocked-bucket",
                name = "mocked/object/path/mocked-file.json"
            )
        },
        avworkspace_namespace = function(...) "mocked-billing-project",
        .package = "AnVILGCP"
    )

    result <- drs_resolve(
        "v2_b3b815c7-b012-37b8-9866-1cb44b597924",
        backend = "anvil", uri = test_uri
    )

    # drs_resolve() must forward the full drs:// URI, not the bare id
    expect_equal(captured_source, test_uri)

    expect_s3_class(result, "tbl_df")
    expect_equal(nrow(result), 1L)
    expect_setequal(
        names(result),
        c(
            "id", "name", "size", "accessUrl", "backend",
            "bucket", "gsName", "billingProject"
        )
    )
    expect_equal(result$id, "v2_b3b815c7-b012-37b8-9866-1cb44b597924")
    expect_equal(result$name, "mocked-file.json")
    expect_equal(result$size, 12345)
    expect_equal(result$accessUrl, "https://storage.googleapis.com/mocked/signed-url")
    expect_equal(result$backend, "anvil")

    # bucket/gsName/billingProject power the retrieval script in mod_checkout
    expect_equal(result$bucket, "mocked-bucket")
    expect_equal(result$gsName, "mocked/object/path/mocked-file.json")
    expect_equal(result$billingProject, "mocked-billing-project")
})
