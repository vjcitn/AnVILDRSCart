#' @name mod_columns
#'
#' @title Shiny module: catalog column picker
#'
#' @description Checkbox group listing every column of the anvil catalog
#'   (see `.anvil_catalog()` in `catalog-data`); the checked columns are
#'   the ones `mod_catalog_server()` displays (ADR 0006). The starterkit
#'   catalog has a fixed display, so the picker does not affect it.
#'
#' @keywords internal
NULL

.DEFAULT_COLUMNS <- c("name", "size", "uri")

# "pfb:" is on nearly every AnVIL column, so it is noise in a label
.column_label <- function(x) sub("^pfb:", "", x)

.anvil_display <- function(cat_df, columns) {
    columns <- intersect(columns, names(cat_df))
    if (!length(columns)) {
        columns <- "name"
    }
    # uri is long and opaque: always rightmost
    columns <- c(setdiff(columns, "uri"), intersect(columns, "uri"))
    display <- cat_df[, columns, drop = FALSE]
    names(display) <- .column_label(columns)
    display
}

#' @rdname mod_columns
mod_columns_ui <- function(id) {
    ns <- shiny::NS(id)
    shiny::tagList(
        shiny::helpText(
            "Choose the columns shown in the Catalog tab ",
            "(applies to the AnVIL source only)."
        ),
        shiny::checkboxGroupInput(
            ns("columns"), "Catalog columns",
            choices = .DEFAULT_COLUMNS, selected = .DEFAULT_COLUMNS
        )
    )
}

#' @rdname mod_columns
#'
#' @param id module id.
#' @param backend `reactive` returning `"starterkit"` or `"anvil"`.
#' @param anvil_catalog `reactive` returning the anvil catalog data.frame.
#'
#' @return `mod_columns_server()` returns a `reactive` giving the names of
#'   the checked columns.
mod_columns_server <- function(id, backend, anvil_catalog) {
    shiny::moduleServer(id, function(input, output, session) {
        shiny::observe({
            shiny::req(identical(backend(), "anvil"))
            available <- names(anvil_catalog())
            choices <- c(
                setdiff(.DEFAULT_COLUMNS, "uri"),
                setdiff(available, .DEFAULT_COLUMNS), "uri"
            )
            shiny::updateCheckboxGroupInput(
                session, "columns",
                choices = stats::setNames(choices, .column_label(choices)),
                selected = shiny::isolate(input$columns)
            )
        })

        shiny::reactive(input$columns)
    })
}
