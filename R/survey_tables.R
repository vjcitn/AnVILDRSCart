#' @name survey_tables
#'
#' @title Find file references in a workspace's data tables
#'
#' @description Counts the values holding `drs://`, `gs://` or `s3://`
#'   references in each column of the current AnVIL workspace's data
#'   tables, to show which tables could supply files to a cart. Tables are
#'   read in full, so large ones take a while; nothing is changed.
#'
#' @param tables `character()` names of the tables to read, by default all
#'   of them.
#'
#' @return A `data.frame` with one row for each column that has at least
#'   one reference: `table`, `column`, `rows` (in the table), and the
#'   number of rows with each kind of reference, `drs`, `gs` and `s3`.
#'   Tables that cannot be read are skipped with a warning.
#'
#' @examples
#' if (interactive() && requireNamespace("AnVILGCP", quietly = TRUE) &&
#'     nzchar(AnVILGCP::avworkspace_name())) {
#'     survey_tables()
#' }
#' @export
survey_tables <- function(tables = NULL) {
    if (!nzchar(.workspace_name())) {
        stop(
            "survey_tables: no AnVIL workspace is set; use ",
            "AnVILGCP::avworkspace(\"namespace/name\")", call. = FALSE
        )
    }
    if (is.null(tables)) {
        tables <- AnVILGCP::avtables()$table
    }
    none <- data.frame(
        table = character(), column = character(), rows = integer(),
        drs = integer(), gs = integer(), s3 = integer()
    )
    do.call(rbind, c(list(none), lapply(tables, .survey_table)))
}

.survey_table <- function(table) {
    tbl <- tryCatch(AnVILGCP::avtable(table), error = function(e) {
        warning(
            "survey_tables: skipped '", table, "': ", conditionMessage(e),
            call. = FALSE
        )
        NULL
    })
    if (!NROW(tbl)) {
        return(NULL)
    }
    columns <- lapply(tbl, .flatten_column)
    count <- function(scheme) {
        vapply(columns, function(x) sum(grepl(scheme, x, fixed = TRUE)), integer(1))
    }
    result <- data.frame(
        table = table, column = names(tbl), rows = nrow(tbl),
        drs = count("drs://"), gs = count("gs://"), s3 = count("s3://"),
        row.names = NULL
    )
    result[result$drs + result$gs + result$s3 > 0L, ]
}
