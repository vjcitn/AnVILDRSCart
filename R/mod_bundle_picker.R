#' @name mod_bundle_picker
#'
#' @title Shiny module: drill into a DRS bundle to a leaf object
#'
#' @description Given a bundle object (ADR 0002), renders one
#'   `selectInput` per nesting level, each populated from
#'   [drs_bundle_contents()] of the level above, until a leaf object
#'   (`drs_is_bundle() == FALSE`) is reached. The leaf's metadata is
#'   shown as a probe-before-commit preview (ADR 0004) with an
#'   "Add to cart" button.
#'
#'   Nesting depth is bounded by `.BUNDLE_MAX_DEPTH` (8): each level has
#'   its own pre-declared `selectInput`/observer pair, hidden/empty when
#'   not yet reached, rather than dynamically creating and destroying
#'   Shiny inputs/observers per level. This is simpler and leak-free, at
#'   the cost of a fixed (generous) depth limit -- the fixture tree used
#'   in this package's tests is 3 levels deep.
#'
#' @keywords internal
NULL

.BUNDLE_MAX_DEPTH <- 8

#' @rdname mod_bundle_picker
mod_bundle_picker_ui <- function(id) {
    ns <- shiny::NS(id)
    shiny::tagList(
        lapply(seq_len(.BUNDLE_MAX_DEPTH), function(level) {
            shiny::uiOutput(ns(paste0("level_ui_", level)))
        }),
        shiny::uiOutput(ns("leaf_preview"))
    )
}

#' @rdname mod_bundle_picker
#'
#' @param id module id.
#' @param root_object `reactive` returning the bundle object (as from
#'   [drs_get_object()]) to drill into, or `NULL`.
#' @param base_url `reactive` returning the starterkit `base_url`.
#' @param on_add_to_cart `function(object)` called with the leaf object
#'   when "Add to cart" is clicked.
mod_bundle_picker_server <- function(id, root_object, base_url, on_add_to_cart) {
    shiny::moduleServer(id, function(input, output, session) {
        ns <- session$ns
        path_ids <- shiny::reactiveVal(character(0))

        shiny::observeEvent(root_object(), {
            path_ids(character(0))
        })

        objects_chain <- shiny::reactive({
            root <- root_object()
            if (is.null(root)) {
                return(list())
            }
            chain <- list(root)
            for (child_id in path_ids()) {
                nxt <- tryCatch(drs_get_object(child_id, base_url()), error = function(e) NULL)
                if (is.null(nxt)) {
                    break
                }
                chain[[length(chain) + 1]] <- nxt
            }
            chain
        })

        for (level in seq_len(.BUNDLE_MAX_DEPTH)) {
            local({
                this_level <- level
                input_id <- paste0("select_", this_level)

                output[[paste0("level_ui_", this_level)]] <- shiny::renderUI({
                    chain <- objects_chain()
                    if (length(chain) < this_level) {
                        return(NULL)
                    }
                    obj <- chain[[this_level]]
                    if (!drs_is_bundle(obj)) {
                        return(NULL)
                    }
                    children <- drs_bundle_contents(obj)
                    selected <- if (length(path_ids()) >= this_level) {
                        path_ids()[[this_level]]
                    } else {
                        ""
                    }
                    shiny::selectInput(
                        ns(input_id),
                        label = sprintf("Level %d -- contents of '%s':", this_level, obj$name),
                        choices = c(
                            "-- choose --" = "",
                            stats::setNames(children$id, children$name)
                        ),
                        selected = selected
                    )
                })

                shiny::observeEvent(input[[input_id]], {
                    sel <- input[[input_id]]
                    current <- path_ids()
                    kept <- if (length(current) >= this_level) {
                        current[seq_len(this_level - 1)]
                    } else {
                        current
                    }
                    if (is.null(sel) || !nzchar(sel)) {
                        path_ids(kept)
                    } else {
                        path_ids(c(kept, sel))
                    }
                }, ignoreInit = TRUE)
            })
        }

        output$leaf_preview <- shiny::renderUI({
            chain <- objects_chain()
            if (!length(chain)) {
                return(NULL)
            }
            last_obj <- chain[[length(chain)]]
            if (drs_is_bundle(last_obj)) {
                return(NULL)
            }
            shiny::tagList(
                shiny::tags$div(
                    class = "well",
                    shiny::tags$strong(last_obj$name), shiny::tags$br(),
                    sprintf(
                        "%s bytes -- %s", last_obj$size,
                        if (is.null(last_obj$mime_type)) "unknown mime type" else last_obj$mime_type
                    )
                ),
                shiny::actionButton(ns("add_leaf"), "Add to cart", class = "btn-primary btn-sm")
            )
        })

        shiny::observeEvent(input$add_leaf, {
            chain <- objects_chain()
            if (!length(chain)) {
                return()
            }
            last_obj <- chain[[length(chain)]]
            if (!drs_is_bundle(last_obj)) {
                on_add_to_cart(last_obj)
            }
        })

        invisible(NULL)
    })
}
