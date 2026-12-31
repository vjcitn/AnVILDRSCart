test_that("survey_tables counts references, including in list columns", {
    skip_if_not_installed("AnVILGCP")
    testthat::local_mocked_bindings(
        avworkspace_name = function(...) "mocked-workspace",
        avtables = function(...) data.frame(table = c("a", "plain", "bad")),
        avtable = function(table, ...) {
            switch(table,
                a = tibble::tibble(
                    id = 1:2, f = c("drs://x", NA),
                    l = list(c("gs://1", "gs://2"), "s3://z")
                ),
                plain = tibble::tibble(z = 1),
                stop("no access")
            )
        },
        .package = "AnVILGCP"
    )
    expect_warning(result <- survey_tables(), "skipped 'bad': no access")
    expect_equal(result$column, c("f", "l"))
    expect_equal(result$drs, c(1, 0))
    expect_equal(result$gs, c(0, 1))
    expect_equal(result$s3, c(0, 1))
    expect_equal(nrow(survey_tables("plain")), 0)
})

test_that("survey_tables needs a workspace", {
    skip_if_not_installed("AnVILGCP")
    testthat::local_mocked_bindings(
        avworkspace_name = function(...) "", .package = "AnVILGCP"
    )
    expect_error(survey_tables(), "no AnVIL workspace is set")
})
