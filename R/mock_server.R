#' @name mock-server
#'
#' @title In-process mock GA4GH DRS server
#'
#' @description Launches a background R process (via the `callr` package)
#'   running a small `plumber` router that serves the subset of the
#'   GA4GH DRS 1.1 API used by [drs_get_object()] / [drs_get_access_url()],
#'   backed by static fixtures captured from a real
#'   `ga4gh-starter-kit-drs` container. Intended for environments where
#'   Docker is unavailable (e.g. a Terra/AnVIL interactive session that is
#'   itself already a container) but a real, listening HTTP endpoint is
#'   still wanted for demos or interactive testing of the Shiny cart. See
#'   `inst/ADRs/0005-mock-plumber-server.md`.
#'
#' @param port `integer(1)` TCP port to bind the mock server to, default
#'   `4600` (distinct from the real starter-kit container's default
#'   `4500`, so both can run side by side).
#'
#' @param fixture_dir,content_dir `character(1)` paths to the fixture
#'   JSON files and raw content files, respectively. Default to the
#'   package's bundled `inst/mockserver/{fixtures,content}`.
#'
#' @return `start_mock_drs_server()` returns a `callr::r_bg` process
#'   object (also printed with its base URL); pass it to
#'   [stop_mock_drs_server()] to shut the server down.
#'
#' @examples
#' if (interactive()) {
#'     p <- start_mock_drs_server()
#'     drs_resolve(
#'         "1a570e4e-2489-4218-9333-f65549495872",
#'         base_url = "http://127.0.0.1:4600", backend = "starterkit"
#'     )
#'     stop_mock_drs_server(p)
#' }
#' @export
start_mock_drs_server <- function(port = 4600,
    fixture_dir = system.file("mockserver/fixtures", package = "AnVILDRSCart"),
    content_dir = system.file("mockserver/content", package = "AnVILDRSCart")) {
    if (!requireNamespace("callr", quietly = TRUE)) {
        stop("start_mock_drs_server: the 'callr' package is required", call. = FALSE)
    }
    if (!requireNamespace("plumber", quietly = TRUE)) {
        stop("start_mock_drs_server: the 'plumber' package is required", call. = FALSE)
    }
    plumber_file <- system.file("mockserver/plumber.R", package = "AnVILDRSCart")
    if (!nzchar(plumber_file)) {
        stop(
            "start_mock_drs_server: could not locate inst/mockserver/plumber.R; ",
            "is AnVILDRSCart loaded (library() or devtools::load_all())?",
            call. = FALSE
        )
    }
    if (!nzchar(fixture_dir) || !nzchar(content_dir)) {
        stop(
            "start_mock_drs_server: could not locate bundled fixtures; ",
            "is AnVILDRSCart loaded (library() or devtools::load_all())?",
            call. = FALSE
        )
    }

    process <- callr::r_bg(
        function(plumber_file, port, fixture_dir, content_dir) {
            Sys.setenv(
                ANVILDRSCART_MOCK_FIXTURE_DIR = fixture_dir,
                ANVILDRSCART_MOCK_CONTENT_DIR = content_dir
            )
            plumber::pr_run(
                plumber::pr(plumber_file), host = "127.0.0.1", port = port
            )
        },
        args = list(
            plumber_file = plumber_file, port = port,
            fixture_dir = fixture_dir, content_dir = content_dir
        ),
        stdout = "|", stderr = "|"
    )

    base_url <- sprintf("http://127.0.0.1:%d", port)
    deadline <- Sys.time() + 10
    repeat {
        if (!process$is_alive()) {
            stop(
                "start_mock_drs_server: background process exited early:\n",
                paste(process$read_all_error_lines(), collapse = "\n"),
                call. = FALSE
            )
        }
        reachable <- tryCatch(
            httr::GET(
                paste0(base_url, "/ga4gh/drs/v1/service-info"), httr::timeout(1)
            )$status_code == 200,
            error = function(e) FALSE
        )
        if (reachable) {
            break
        }
        if (Sys.time() > deadline) {
            process$kill()
            stop(
                "start_mock_drs_server: server did not become reachable at ",
                base_url, call. = FALSE
            )
        }
        Sys.sleep(0.2)
    }

    message("mock DRS server listening at ", base_url)
    process
}

#' @rdname mock-server
#'
#' @param process a `callr::r_bg` process object, as returned by
#'   [start_mock_drs_server()].
#'
#' @export
stop_mock_drs_server <- function(process) {
    if (!is.null(process) && process$is_alive()) {
        process$kill()
    }
    invisible(NULL)
}
