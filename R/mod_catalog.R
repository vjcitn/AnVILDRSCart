#' @name mod_catalog
#'
#' @title Shiny module: catalog browser
#'
#' @description Renders the seed catalog for the current backend as a
#'   table. Under `backend = "starterkit"`, each row's metadata is
#'   probed via [drs_get_object()]; a leaf row offers "Add to cart"
#'   directly, a bundle row hands off to [mod_bundle_picker_server()]
#'   for recursive drill-down (ADR 0002/0004). Under `backend = "anvil"`,
#'   there is no cheap metadata-only DRS probe (`AnVILGCP::drs_hub()`
#'   performs full resolution in one step, and AnVIL DRS ids are not
#'   bundles in practice), so rows can be added to the cart directly;
#'   name/size come along for free from the workspace's `anvil_file`
#'   table (see `.anvil_catalog()` in `catalog-data`) rather than from a
#'   DRS call, and the access URL/bucket path become known only at
#'   checkout.
#'
#' @keywords internal
NULL

#' @rdname mod_catalog
mod_catalog_ui <- function(id) {
    ns <- shiny::NS(id)
    shiny::tagList(
        shiny::uiOutput(ns("notice")),
        DT::DTOutput(ns("catalog_table")),
        shiny::uiOutput(ns("selected_panel"))
    )
}

#' @rdname mod_catalog
#'
#' @param id module id.
#' @param backend `reactive` returning `"starterkit"` or `"anvil"`.
#' @param base_url `reactive` returning the starterkit `base_url`.
#' @param on_add_to_cart `function(object_or_row)` called with either a
#'   leaf object (starterkit) or a one-row catalog data.frame (anvil)
#'   when "Add to cart" is clicked.
#' @param anvil_catalog `reactive` returning the anvil catalog data.frame.
#' @param columns `reactive` returning the names of the anvil catalog
#'   columns to display, as from `mod_columns_server()`.
mod_catalog_server <- function(id, backend, base_url, on_add_to_cart,
    anvil_catalog, columns) {
    shiny::moduleServer(id, function(input, output, session) {
        ns <- session$ns

        catalog <- shiny::reactive({
            if (identical(backend(), "starterkit")) {
                .STARTERKIT_SEED_CATALOG
            } else {
                anvil_catalog()
            }
        })

        # metadata probe, starterkit only; one drs_get_object() per seed
        # row, so bundle/leaf status is known before the user picks a row
        probed <- shiny::reactive({
            cat_df <- catalog()
            if (!identical(backend(), "starterkit")) {
                return(cat_df)
            }
            objs <- lapply(cat_df$id, function(id) {
                tryCatch(drs_get_object(id, base_url()), error = function(e) NULL)
            })
            cat_df$is_bundle <- vapply(objs, function(o) !is.null(o) && drs_is_bundle(o), logical(1))
            cat_df$name <- vapply(objs, function(o) if (is.null(o)) NA_character_ else o$name, character(1))
            cat_df$.obj <- objs
            cat_df
        })

        output$notice <- shiny::renderUI({
            notice <- attr(catalog(), "notice")
            if (!is.null(notice)) {
                shiny::div(class = "alert alert-warning", notice)
            }
        })

        output$catalog_table <- DT::renderDT({
            cat_df <- probed()
            display_cols <- if (identical(backend(), "starterkit")) {
                data.frame(
                    id = cat_df$id, name = cat_df$name,
                    type = ifelse(cat_df$is_bundle, "bundle", "leaf"),
                    stringsAsFactors = FALSE
                )
            } else {
                .anvil_display(cat_df, columns())
            }
            DT::datatable(
                display_cols, selection = "single", rownames = FALSE,
                options = list(scrollX = TRUE)
            )
        })

        selected_row <- shiny::reactive({
            sel <- input$catalog_table_rows_selected
            cat_df <- probed()
            if (is.null(sel) || !NROW(cat_df)) {
                return(NULL)
            }
            cat_df[sel, , drop = FALSE]
        })

        output$selected_panel <- shiny::renderUI({
            row <- selected_row()
            if (is.null(row)) {
                return(NULL)
            }
            if (!identical(backend(), "starterkit")) {
                has_name <- !is.na(row$name) && nzchar(row$name)
                return(shiny::tagList(
                    if (has_name) shiny::tags$p(shiny::tags$strong(row$name)),
                    shiny::tags$p(shiny::tags$code(row$uri)),
                    if (!is.na(row$size)) shiny::tags$p(sprintf("%s bytes", row$size)),
                    shiny::actionButton(ns("add_anvil_row"), "Add to cart", class = "btn-primary btn-sm")
                ))
            }
            if (isTRUE(row$is_bundle)) {
                mod_bundle_picker_ui(ns("picker"))
            } else {
                shiny::tagList(
                    shiny::tags$div(
                        class = "well",
                        shiny::tags$strong(row$name), shiny::tags$br(),
                        sprintf("%s bytes", row$.obj[[1]]$size)
                    ),
                    shiny::actionButton(ns("add_leaf_row"), "Add to cart", class = "btn-primary btn-sm")
                )
            }
        })

        shiny::observeEvent(input$add_anvil_row, {
            row <- selected_row()
            if (!is.null(row)) {
                on_add_to_cart(row)
            }
        })

        shiny::observeEvent(input$add_leaf_row, {
            row <- selected_row()
            if (!is.null(row)) {
                on_add_to_cart(row$.obj[[1]])
            }
        })

        bundle_root <- shiny::reactive({
            row <- selected_row()
            if (is.null(row) || !identical(backend(), "starterkit") || !isTRUE(row$is_bundle)) {
                return(NULL)
            }
            row$.obj[[1]]
        })

        mod_bundle_picker_server("picker", bundle_root, base_url, on_add_to_cart)

        invisible(NULL)
    })
}
