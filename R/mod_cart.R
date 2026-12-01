#' @name mod_cart
#'
#' @title Shiny module: the cart
#'
#' @description Holds the session-scoped cart as a `reactiveVal`
#'   data.frame (ADR 0004: no database, no persistence beyond the
#'   session). Only leaf items are ever added -- [mod_catalog_server()]
#'   and [mod_bundle_picker_server()] are responsible for only calling
#'   `add_item()` with resolved leaf objects/rows, never a bundle.
#'   Columns: `id`, `name`, `size`, `backend`, `uri` (`NA` for
#'   starterkit items, the full `drs://` URI for anvil items).
#'
#' @keywords internal
NULL

#' @rdname mod_cart
mod_cart_ui <- function(id) {
    ns <- shiny::NS(id)
    shiny::tagList(
        DT::DTOutput(ns("cart_table")),
        shiny::actionButton(ns("remove_selected"), "Remove selected"),
        shiny::tags$p(shiny::textOutput(ns("summary")))
    )
}

.EMPTY_CART <- data.frame(
    id = character(0), name = character(0), size = numeric(0),
    backend = character(0), uri = character(0), stringsAsFactors = FALSE
)

#' @rdname mod_cart
#'
#' @param id module id.
#'
#' @return a `list(items = reactive, add_item = function, clear = function)`
#'   where `items()` is the current cart data.frame, `add_item(id, name,
#'   size, backend, uri = NA)` appends a row (no-op if `id` already
#'   present), and `clear()` empties the cart.
mod_cart_server <- function(id) {
    shiny::moduleServer(id, function(input, output, session) {
        cart <- shiny::reactiveVal(.EMPTY_CART)

        add_item <- function(id, name, size, backend, uri = NA_character_) {
            current <- cart()
            if (id %in% current$id) {
                return(invisible(NULL))
            }
            new_row <- data.frame(
                id = id, name = name, size = as.numeric(size),
                backend = backend, uri = uri, stringsAsFactors = FALSE
            )
            cart(rbind(current, new_row))
            invisible(NULL)
        }

        output$cart_table <- DT::renderDT({
            DT::datatable(
                cart()[, c("id", "name", "size", "backend")],
                selection = "multiple", rownames = FALSE
            )
        })

        shiny::observeEvent(input$remove_selected, {
            sel <- input$cart_table_rows_selected
            if (length(sel)) {
                cart(cart()[-sel, , drop = FALSE])
            }
        })

        output$summary <- shiny::renderText({
            current <- cart()
            sprintf(
                "%d item(s), %s bytes total", nrow(current),
                format(sum(current$size, na.rm = TRUE), big.mark = ",")
            )
        })

        clear <- function() cart(.EMPTY_CART)

        list(
            items = shiny::reactive(cart()),
            add_item = add_item,
            clear = clear
        )
    })
}
