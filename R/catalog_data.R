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
#'   documented in `AnVILGCP::drs_hub()`'s own `@examples`) are only a
#'   fallback for when no live workspace is reachable (e.g. local
#'   development).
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

.anvil_workspace_available <- function() {
    requireNamespace("AnVILGCP", quietly = TRUE) &&
        isTRUE(tryCatch(
            nzchar(AnVILGCP::avworkspace_namespace()),
            error = function(e) FALSE
        ))
}

#' @rdname catalog-data
#'
#' @description `.anvil_catalog()` returns the live workspace's
#'   `anvil_file` table when a Terra/AnVIL workspace is reachable: the
#'   core columns `uri`/`name`/`size`, then every other column of the
#'   table under its original name (ADR 0006). It falls back to
#'   `.ANVIL_SEED_CATALOG` otherwise (no `AnVILGCP`, no workspace
#'   namespace, or the table pull itself fails).
.anvil_catalog <- function() {
    if (!.anvil_workspace_available()) {
        return(.ANVIL_SEED_CATALOG)
    }
    tbl <- tryCatch(AnVILGCP::avtable("anvil_file"), error = function(e) NULL)
    if (is.null(tbl) || !NROW(tbl) || !"pfb:drs_uri" %in% names(tbl)) {
        return(.ANVIL_SEED_CATALOG)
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
