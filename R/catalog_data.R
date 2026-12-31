#' @name catalog-data
#'
#' @title Seed catalogs for the shopping-cart app
#'
#' @description Small, hardcoded seed catalogs used to populate the
#'   catalog browser on app start. The `starterkit` catalog uses the two
#'   GA4GH starter-kit quickstart ids this package's tests already
#'   exercise (one leaf object, one nested bundle; see ADR 0002/0005).
#'   The `anvil` catalog is normally the current Terra/AnVIL workspace's
#'   own `anvil_file` data table (`AnVILGCP::avtable("anvil_file")`'s
#'   `pfb:drs_uri`/`pfb:file_name`/`pfb:file_size` columns, as surfaced
#'   by `AnVIL::avtables()`); the hardcoded URIs here (the same examples
#'   documented in `AnVILGCP::drs_hub()`'s own `@examples`) are only for
#'   local development, when there is no workspace.
#'
#' @keywords internal
NULL

.STARTERKIT_SEED_CATALOG <- data.frame(
    id = c(
        "1a570e4e-2489-4218-9333-f65549495872",
        "b8cd0667-2c33-4c9f-967b-161b905932c9"
    ),
    label = c(
        "Phenopackets, Cao family, Patient 1 (single object)",
        "Open dataset of 384 phenopackets (bundle)"
    ),
    stringsAsFactors = FALSE
)

.ANVIL_SEED_CATALOG <- data.frame(
    uri = c(
        "drs://drs.anv0:v2_b3b815c7-b012-37b8-9866-1cb44b597924",
        "drs://drs.anv0:v2_2823eac3-77ae-35e4-b674-13dfab629dc5",
        "drs://drs.anv0:v2_c6077800-4562-30e3-a0ff-aa03a7e0e24f"
    ),
    name = NA_character_,
    size = NA_real_,
    stringsAsFactors = FALSE
)

# "" when there is no current workspace. The namespace is no guide to this:
# AnVILGCP falls back to the gcloud project for it.
.workspace_name <- function() {
    if (!requireNamespace("AnVILGCP", quietly = TRUE)) {
        return("")
    }
    tryCatch({
        name <- AnVILGCP::avworkspace_name(warn = FALSE)
        if (!nzchar(name)) {
            # AnVILGCP remembers an empty name; NA makes it read
            # WORKSPACE_NAME again, in case it has been set since
            name <- AnVILGCP::avworkspace_name(NA, warn = FALSE)
        }
        name
    }, error = function(e) "")
}

#' @rdname catalog-data
#'
#' @description `.anvil_catalog()` returns the current workspace's
#'   `anvil_file` table: the core columns `uri`/`name`/`size`, then every
#'   other column of the table under its original name (ADR 0006). If that
#'   table cannot be used, the result has no rows. `.ANVIL_SEED_CATALOG` is
#'   returned only when there is no current workspace. In both cases the
#'   `"notice"` attribute holds an explanation, which the Catalog tab shows.
.anvil_catalog <- function() {
    if (!nzchar(.workspace_name())) {
        return(structure(
            .ANVIL_SEED_CATALOG,
            notice = "No workspace is set. These are example files only."
        ))
    }
    tbl <- tryCatch(AnVILGCP::avtable("anvil_file"), error = identity)
    problem <- if (inherits(tbl, "error")) {
        paste0("could not be read (", trimws(conditionMessage(tbl)), ").")
    } else if (!"pfb:drs_uri" %in% names(tbl)) {
        "has no 'pfb:drs_uri' column."
    } else if (!NROW(tbl)) {
        "is empty."
    }
    if (!is.null(problem)) {
        return(structure(
            .ANVIL_SEED_CATALOG[0L, ],
            notice = paste(
                "No files to show: this workspace's 'anvil_file' table", problem,
                "Run survey_tables() to look for DRS references in its other tables."
            )
        ))
    }
    core <- data.frame(
        uri = tbl[["pfb:drs_uri"]],
        name = if ("pfb:file_name" %in% names(tbl)) tbl[["pfb:file_name"]] else NA_character_,
        size = if ("pfb:file_size" %in% names(tbl)) as.numeric(tbl[["pfb:file_size"]]) else NA_real_,
        stringsAsFactors = FALSE
    )
    extra_names <- setdiff(
        names(tbl),
        c("pfb:drs_uri", "pfb:file_name", "pfb:file_size", names(core))
    )
    core[extra_names] <- lapply(extra_names, function(nm) .flatten_column(tbl[[nm]]))
    core
}

.flatten_column <- function(x) {
    if (!is.list(x)) {
        return(x)
    }
    vapply(x, function(el) paste(unlist(el), collapse = ", "), character(1))
}
