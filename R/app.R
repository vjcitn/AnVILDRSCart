#' @name drs-cart-app
#'
#' @title DRS shopping-cart Shiny application
#'
#' @description The M2 application described in
#'   `inst/ADRs/0004-shiny-cart-architecture.md`: browse a catalog of DRS
#'   objects (drilling into bundles as needed), collect leaf items in a
#'   cart, and resolve/download the full cart at checkout. Works against
#'   three source choices, selected by one top-level input that changes
#'   no other call site (ADR 0001):
#'
#'   - `"starterkit"`: a real `ga4gh-starter-kit-drs` container at a
#'     user-supplied `base_url` (default `http://localhost:4500`).
#'   - `"mock"`: the in-process plumber mock from ADR 0005 -- started
#'     automatically on app launch and stopped on session end, for
#'     environments (e.g. inside AnVIL/Terra) where Docker is
#'     unavailable. Behaves identically to `"starterkit"` to the rest of
#'     the app; only the `base_url` differs.
#'   - `"anvil"`: `AnVILGCP::drs_hub()`, gated behind
#'     `GCPtools::gcloud_exists()`.
#'
#' @param local `logical(1)`. By default the app does not start unless there
#'   is a current AnVIL workspace, that is, `WORKSPACE_NAME` is set or
#'   `AnVILGCP::avworkspace_name()` has been given a name. Use
#'   `local = TRUE` to run without one, for development against the Docker
#'   or mock server.
#'
#' @return `run_cart_app()` launches the app with [shiny::runApp()] and
#'   does not return until the app is stopped.
#'
#' @examples
#' if (interactive()) {
#'     run_cart_app(local = TRUE)
#' }
#' @export
run_cart_app <- function(local = FALSE) {
    if (!isTRUE(local) && !nzchar(.workspace_name())) {
        stop(
            "run_cart_app: no AnVIL workspace is set (WORKSPACE_NAME is empty).\n",
            "  Set one with AnVILGCP::avworkspace(\"namespace/name\"), or use\n",
            "  run_cart_app(local = TRUE) to run without a workspace.",
            call. = FALSE
        )
    }
    shiny::shinyApp(ui = .drs_cart_ui(), server = .drs_cart_server)
}

.gcloud_available <- function() {
    requireNamespace("GCPtools", quietly = TRUE) &&
        isTRUE(tryCatch(GCPtools::gcloud_exists(), error = function(e) FALSE))
}

.drs_cart_ui <- function() {
    source_choices <- c(
        "Local Docker container" = "starterkit",
        "In-process mock (no Docker)" = "mock"
    )
    if (.gcloud_available()) {
        source_choices <- c(source_choices, "AnVIL (drs_hub)" = "anvil")
    }

    shiny::fluidPage(
        shiny::titlePanel("AnVIL DRS Shopping Cart"),
        shiny::sidebarLayout(
            shiny::sidebarPanel(
                shiny::radioButtons("source", "DRS source", choices = source_choices),
                if (!.gcloud_available()) {
                    shiny::helpText(
                        "AnVIL (drs_hub) option hidden: GCPtools::gcloud_exists() ",
                        "did not report a usable gcloud."
                    )
                },
                shiny::conditionalPanel(
                    "input.source == 'starterkit'",
                    shiny::textInput("base_url", "base_url", value = "http://localhost:4500")
                ),
                shiny::conditionalPanel(
                    "input.source == 'mock'",
                    shiny::helpText("Mock server auto-starts on port 4600.")
                ),
                shiny::conditionalPanel(
                    "input.source == 'anvil'",
                    shiny::helpText(
                        "Resolves via AnVILGCP::drs_hub(); requires a live gcloud access token."
                    )
                )
            ),
            shiny::mainPanel(
                shiny::tabsetPanel(
                    shiny::tabPanel("Catalog", mod_catalog_ui("catalog")),
                    shiny::tabPanel("Columns", mod_columns_ui("columns")),
                    shiny::tabPanel("Cart", mod_cart_ui("cart")),
                    shiny::tabPanel("Checkout", mod_checkout_ui("checkout"))
                )
            )
        )
    )
}

.drs_cart_server <- function(input, output, session) {
    mock_process <- shiny::reactiveVal(NULL)

    shiny::observeEvent(input$source,
        {
            if (identical(input$source, "mock") && is.null(mock_process())) {
                proc <- start_mock_drs_server(port = 4600)
                mock_process(proc)
            }
        },
        ignoreNULL = TRUE
    )

    shiny::onSessionEnded(function() {
        proc <- shiny::isolate(mock_process())
        if (!is.null(proc)) {
            stop_mock_drs_server(proc)
        }
    })

    backend <- shiny::reactive(if (identical(input$source, "anvil")) "anvil" else "starterkit")
    base_url <- shiny::reactive({
        if (identical(input$source, "mock")) {
            "http://127.0.0.1:4600"
        } else {
            input$base_url
        }
    })

    cart <- mod_cart_server("cart")

    on_add_to_cart <- function(object_or_row) {
        if (is.data.frame(object_or_row)) {
            cart$add_item(
                id = object_or_row$uri, name = object_or_row$name,
                size = object_or_row$size,
                backend = "anvil", uri = object_or_row$uri
            )
        } else {
            cart$add_item(
                id = object_or_row$id, name = object_or_row$name,
                size = object_or_row$size, backend = "starterkit", uri = NA_character_
            )
        }
    }

    anvil_catalog <- shiny::reactive(.anvil_catalog())
    columns <- mod_columns_server("columns", backend, anvil_catalog)
    mod_catalog_server(
        "catalog", backend, base_url, on_add_to_cart, anvil_catalog, columns
    )
    mod_checkout_server("checkout", cart$items, backend, base_url)
}
