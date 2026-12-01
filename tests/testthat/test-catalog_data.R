# Tests for .anvil_catalog()'s live-workspace pull and its fallback to
# .ANVIL_SEED_CATALOG when no workspace is reachable.

test_that(".anvil_catalog falls back to the seed catalog with no live workspace", {
    skip_if_not_installed("AnVILGCP")

    testthat::local_mocked_bindings(
        avworkspace_namespace = function(...) stop("no workspace"),
        .package = "AnVILGCP"
    )

    cat_df <- .anvil_catalog()
    expect_identical(cat_df, .ANVIL_SEED_CATALOG)
})

test_that(".anvil_catalog transforms a live avtable('anvil_file') pull", {
    skip_if_not_installed("AnVILGCP")

    testthat::local_mocked_bindings(
        avworkspace_namespace = function(...) "mocked-billing-project",
        avtable = function(table, ...) {
            testthat::expect_equal(table, "anvil_file")
            data.frame(
                `pfb:drs_uri` = c(
                    "drs://drs.anv0:v2_a", "drs://drs.anv0:v2_b"
                ),
                `pfb:file_name` = c("sample1.bam", "sample2.bam"),
                `pfb:file_size` = c(1000, 2000),
                check.names = FALSE, stringsAsFactors = FALSE
            )
        },
        .package = "AnVILGCP"
    )

    cat_df <- .anvil_catalog()
    expect_equal(cat_df$uri, c("drs://drs.anv0:v2_a", "drs://drs.anv0:v2_b"))
    expect_equal(cat_df$name, c("sample1.bam", "sample2.bam"))
    expect_equal(cat_df$size, c(1000, 2000))
})

test_that(".anvil_catalog falls back when the live table pull fails", {
    skip_if_not_installed("AnVILGCP")

    testthat::local_mocked_bindings(
        avworkspace_namespace = function(...) "mocked-billing-project",
        avtable = function(table, ...) stop("table not found"),
        .package = "AnVILGCP"
    )

    cat_df <- .anvil_catalog()
    expect_identical(cat_df, .ANVIL_SEED_CATALOG)
})
