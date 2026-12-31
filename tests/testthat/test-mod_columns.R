.wide_catalog <- data.frame(
    uri = "drs://x/a", name = "a.bam", size = 10,
    `pfb:reference_assembly.items` = "GRCh38", `pfb:file_format` = ".bam",
    check.names = FALSE, stringsAsFactors = FALSE
)

test_that(".anvil_display shows picked columns with uri rightmost", {
    display <- .anvil_display(
        .wide_catalog, c("uri", "name", "pfb:reference_assembly.items")
    )
    expect_equal(names(display), c("name", "reference_assembly.items", "uri"))
    expect_equal(display$reference_assembly.items, "GRCh38")
})

test_that(".anvil_display falls back to name when nothing usable is picked", {
    expect_equal(names(.anvil_display(.wide_catalog, NULL)), "name")
    expect_equal(names(.anvil_display(.wide_catalog, "absent")), "name")
})

test_that("mod_columns offers every catalog column and returns the picks", {
    sent <- NULL
    testthat::local_mocked_bindings(
        updateCheckboxGroupInput = function(session, inputId, choices, selected, ...) {
            sent <<- list(choices = choices, selected = selected)
        },
        .package = "shiny"
    )
    shiny::testServer(
        mod_columns_server,
        args = list(
            backend = shiny::reactive("anvil"),
            anvil_catalog = shiny::reactive(.wide_catalog)
        ),
        {
            session$setInputs(columns = c("name", "pfb:file_format"))
            expect_setequal(sent$choices, names(.wide_catalog))
            expect_true("file_format" %in% names(sent$choices))
            expect_equal(session$returned(), c("name", "pfb:file_format"))
        }
    )
})
