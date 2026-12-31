# Tests for .anvil_catalog()'s live-workspace pull, and for what it gives
# when there is no workspace or no usable table.

test_that(".anvil_catalog gives labelled examples when no workspace is set", {
    skip_if_not_installed("AnVILGCP")

    testthat::local_mocked_bindings(
        avworkspace_namespace = function(...) "project-from-gcloud",
        avworkspace_name = function(...) "",
        .package = "AnVILGCP"
    )

    cat_df <- .anvil_catalog()
    expect_equal(cat_df$uri, .ANVIL_SEED_CATALOG$uri)
    expect_match(attr(cat_df, "notice"), "example files only")
})

test_that(".anvil_catalog transforms a live avtable('anvil_file') pull", {
    skip_if_not_installed("AnVILGCP")

    testthat::local_mocked_bindings(
        avworkspace_name = function(...) "mocked-workspace",
        avtable = function(table, ...) {
            testthat::expect_equal(table, "anvil_file")
            data.frame(
                `pfb:drs_uri` = c(
                    "drs://drs.anv0:v2_a", "drs://drs.anv0:v2_b"
                ),
                `pfb:file_name` = c("sample1.bam", "sample2.bam"),
                `pfb:file_size` = c(1000, 2000),
                `pfb:reference_assembly.items` = I(list("GRCh38", c("GRCh38", "hg19"))),
                check.names = FALSE, stringsAsFactors = FALSE
            )
        },
        .package = "AnVILGCP"
    )

    cat_df <- .anvil_catalog()
    expect_equal(cat_df$uri, c("drs://drs.anv0:v2_a", "drs://drs.anv0:v2_b"))
    expect_null(attr(cat_df, "notice"))
    expect_equal(cat_df$name, c("sample1.bam", "sample2.bam"))
    expect_equal(cat_df$size, c(1000, 2000))
    expect_equal(
        names(cat_df), c("uri", "name", "size", "pfb:reference_assembly.items")
    )
    expect_equal(
        cat_df[["pfb:reference_assembly.items"]], c("GRCh38", "GRCh38, hg19")
    )
})

test_that(".anvil_catalog is empty and explains an unusable table", {
    skip_if_not_installed("AnVILGCP")

    notice_for <- function(avtable) {
        testthat::local_mocked_bindings(
            avworkspace_name = function(...) "mocked-workspace",
            avtable = avtable, .package = "AnVILGCP"
        )
        cat_df <- .anvil_catalog()
        expect_equal(nrow(cat_df), 0)
        expect_named(cat_df, c("uri", "name", "size"))
        attr(cat_df, "notice")
    }
    expect_match(notice_for(function(...) stop("does not exist")), "does not exist")
    expect_match(notice_for(function(...) data.frame(x = 1)), "no 'pfb:drs_uri'")
    expect_match(
        notice_for(function(...) data.frame(`pfb:drs_uri` = character(), check.names = FALSE)),
        "is empty"
    )
})

test_that("run_cart_app needs a workspace unless local", {
    skip_if_not_installed("AnVILGCP")
    old <- AnVILGCP::avworkspace_name(warn = FALSE)
    withr::defer(AnVILGCP::avworkspace_name(old))
    withr::local_envvar(WORKSPACE_NAME = "")
    AnVILGCP::avworkspace_name(NA, warn = FALSE)

    expect_error(run_cart_app(), "WORKSPACE_NAME is empty")
    expect_s3_class(run_cart_app(local = TRUE), "shiny.appobj")

    # noticed even though AnVILGCP has remembered the empty name
    withr::local_envvar(WORKSPACE_NAME = "my-workspace")
    expect_s3_class(run_cart_app(), "shiny.appobj")
})
