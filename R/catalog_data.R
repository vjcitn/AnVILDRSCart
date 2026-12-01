#' @name catalog-data
#'
#' @title Seed catalogs for the shopping-cart app
#'
#' @description Small, hardcoded seed catalogs used to populate the
#'   catalog browser on app start. The `starterkit` catalog uses the two
#'   GA4GH starter-kit quickstart ids this package's tests already
#'   exercise (one leaf object, one nested bundle; see ADR 0002/0005).
#'   The `anvil` catalog reuses the example `drs://` URIs documented in
#'   `AnVILGCP::drs_hub()`'s own `@examples`, rather than inventing new
#'   ones.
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
    stringsAsFactors = FALSE
)
