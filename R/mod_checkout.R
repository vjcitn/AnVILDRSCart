#' @name mod_checkout
#'
#' @title Shiny module: checkout
#'
#' @description Resolves every item currently in the cart via
#'   [drs_resolve()], using the app's current `backend`/`base_url` (and,
#'   for anvil items, the item's own stored `drs://` URI) -- the only
#'   place this app calls [drs_resolve()] (ADR 0001: no other module
#'   branches on backend). Renders the resolved access URLs as clickable
#'   links, as selectable plain text (for environments such as AnVIL's
#'   kiosk-mode browser where a `downloadHandler()` file download isn't
#'   deliverable to the user at all), and offers a CSV manifest download
#'   for batch `wget`/`curl`-style fetching where downloads do work. The
#'   commands that fetch the whole cart are presented separately, as a
#'   bash retrieval script shown on the page and offered as a download
#'   (ADR 0007).
#'
#' @keywords internal
NULL

#' @rdname mod_checkout
mod_checkout_ui <- function(id) {
    ns <- shiny::NS(id)
    shiny::tagList(
        shiny::actionButton(ns("resolve"), "Resolve cart", class = "btn-primary"),
        DT::DTOutput(ns("resolved_table")),
        shiny::downloadButton(ns("download_manifest"), "Download manifest (CSV)"),
        shiny::downloadButton(ns("download_script"), "Download retrieval script"),
        shiny::tags$h5("Retrieval script"),
        shiny::verbatimTextOutput(ns("script_text")),
        shiny::tags$h5("Access URLs (signed URLs expire)"),
        shiny::verbatimTextOutput(ns("url_text"))
    )
}

#' @rdname mod_checkout
#'
#' @param id module id.
#' @param cart_items `reactive` returning the cart data.frame (as from
#'   [mod_cart_server()]'s `items()`).
#' @param backend,base_url `reactive`s, as elsewhere in the app.
mod_checkout_server <- function(id, cart_items, backend, base_url) {
    shiny::moduleServer(id, function(input, output, session) {
        resolved <- shiny::reactiveVal(.EMPTY_RESOLVED)

        shiny::observeEvent(input$resolve, {
            items <- cart_items()
            if (!nrow(items)) {
                resolved(.EMPTY_RESOLVED)
                return(invisible(NULL))
            }
            rows <- lapply(seq_len(nrow(items)), function(i) {
                row <- items[i, , drop = FALSE]
                result <- if (identical(row$backend, "starterkit")) {
                    tryCatch(
                        drs_resolve(row$id, base_url = base_url(), backend = "starterkit"),
                        error = function(e) NULL
                    )
                } else {
                    tryCatch(
                        drs_resolve(row$id, backend = "anvil", uri = row$uri),
                        error = function(e) NULL
                    )
                }
                if (is.null(result)) {
                    data.frame(
                        id = row$id, name = row$name, size = row$size,
                        accessUrl = NA_character_, backend = row$backend,
                        bucket = NA_character_, gsName = NA_character_,
                        billingProject = NA_character_, stringsAsFactors = FALSE
                    )
                } else {
                    as.data.frame(result, stringsAsFactors = FALSE)
                }
            })
            resolved(do.call(rbind, rows))
        })

        output$resolved_table <- DT::renderDT({
            df <- resolved()
            df$link <- ifelse(
                is.na(df$accessUrl), "(resolution failed)",
                sprintf('<a href="%s" target="_blank">%s</a>', df$accessUrl, df$accessUrl)
            )
            DT::datatable(
                df[, c("id", "name", "size", "link")],
                escape = FALSE, rownames = FALSE
            )
        })

        output$download_manifest <- shiny::downloadHandler(
            filename = function() "drs_cart_manifest.csv",
            content = function(file) {
                utils::write.csv(resolved(), file, row.names = FALSE)
            }
        )

        output$download_script <- shiny::downloadHandler(
            filename = function() "drs_cart_retrieve.sh",
            content = function(file) {
                writeLines(.retrieval_script(resolved()), file)
            }
        )

        output$script_text <- shiny::renderText({
            df <- resolved()
            if (!nrow(df)) {
                return("(click \"Resolve cart\" to generate the script)")
            }
            paste(.retrieval_script(df), collapse = "\n")
        })

        output$url_text <- shiny::renderText({
            df <- resolved()
            if (!nrow(df)) {
                return("(click \"Resolve cart\" to populate this list)")
            }
            label <- ifelse(is.na(df$name) | !nzchar(df$name), df$id, df$name)
            url <- ifelse(is.na(df$accessUrl), "(resolution failed)", df$accessUrl)
            paste(sprintf("%s\t%s", label, url), collapse = "\n")
        })

        invisible(NULL)
    })
}

.EMPTY_RESOLVED <- data.frame(
    id = character(0), name = character(0), size = numeric(0),
    accessUrl = character(0), backend = character(0),
    bucket = character(0), gsName = character(0),
    billingProject = character(0), stringsAsFactors = FALSE
)
