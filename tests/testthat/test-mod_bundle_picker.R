# Headless shiny::testServer() tests for mod_bundle_picker, exercised
# against the ADR 0005 in-process mock server so they need no Docker.

.skip_unless_mock_deps_available <- function() {
    testthat::skip_if_not_installed("plumber")
    testthat::skip_if_not_installed("callr")
}

.bundle_id <- "b8cd0667-2c33-4c9f-967b-161b905932c9"

test_that("mod_bundle_picker drills down two levels to a leaf and adds it to cart", {
    .skip_unless_mock_deps_available()

    process <- start_mock_drs_server(port = 4610)
    withr::defer(stop_mock_drs_server(process))
    base_url <- "http://127.0.0.1:4610"

    bundle <- drs_get_object(.bundle_id, base_url)
    families <- drs_bundle_contents(bundle)
    family <- drs_get_object(families$id[[1]], base_url)
    individuals <- drs_bundle_contents(family)
    leaf <- drs_get_object(individuals$id[[1]], base_url)
    expect_false(drs_is_bundle(leaf))

    added <- NULL
    on_add_to_cart <- function(object) {
        added <<- object
    }

    shiny::testServer(
        mod_bundle_picker_server,
        args = list(
            root_object = shiny::reactive(bundle),
            base_url = shiny::reactive(base_url),
            on_add_to_cart = on_add_to_cart
        ),
        {
            # level 1 renders the selectInput for the bundle's families
            output$level_ui_1
            expect_equal(path_ids(), character(0))

            session$setInputs(select_1 = families$id[[1]])
            expect_equal(path_ids(), families$id[[1]])

            # level 2 now renders the selectInput for that family's individuals
            output$level_ui_2
            session$setInputs(select_2 = individuals$id[[1]])
            expect_equal(path_ids(), c(families$id[[1]], individuals$id[[1]]))

            # leaf reached: preview renders, add_leaf hands the leaf object back
            output$leaf_preview
            expect_null(added)
            session$setInputs(add_leaf = 1)
            expect_equal(added$id, leaf$id)
            expect_false(drs_is_bundle(added))
        }
    )
})

test_that("mod_bundle_picker resets path_ids when root_object changes", {
    .skip_unless_mock_deps_available()

    process <- start_mock_drs_server(port = 4611)
    withr::defer(stop_mock_drs_server(process))
    mock_url <- "http://127.0.0.1:4611"

    bundle <- drs_get_object(.bundle_id, mock_url)
    families <- drs_bundle_contents(bundle)
    other_root <- drs_get_object(families$id[[1]], mock_url)
    root <- shiny::reactiveVal(bundle)

    shiny::testServer(
        mod_bundle_picker_server,
        args = list(
            root_object = shiny::reactive(root()),
            base_url = shiny::reactive(mock_url),
            on_add_to_cart = function(object) NULL
        ),
        {
            output$level_ui_1
            session$setInputs(select_1 = families$id[[1]])
            expect_equal(path_ids(), families$id[[1]])

            root(other_root)
            session$flushReact()
            expect_equal(path_ids(), character(0))
        }
    )
})
