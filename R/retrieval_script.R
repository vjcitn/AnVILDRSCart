# Build a bash script fetching every resolved cart item (ADR 0007).
# Names and paths come from remote metadata, so all are shell-quoted.
.retrieval_script <- function(df) {
    has_gs <- !is.na(df$bucket) & nzchar(df$bucket) &
        !is.na(df$gsName) & nzchar(df$gsName)
    usable <- has_gs | !is.na(df$accessUrl)
    n_failed <- sum(!usable)
    df <- df[usable, , drop = FALSE]
    has_gs <- has_gs[usable]

    label <- ifelse(is.na(df$name) | !nzchar(df$name), df$id, df$name)
    local_name <- basename(as.character(ifelse(has_gs, df$gsName, label)))
    # same-named objects from different paths must not overwrite each other
    repeated <- stats::ave(seq_along(local_name), local_name, FUN = seq_along)
    local_name <- ifelse(repeated > 1L, paste0(repeated, "_", local_name), local_name)
    dest <- shQuote(paste0("./", local_name))

    commands <- ifelse(
        has_gs,
        sprintf(
            "gcloud storage cp --billing-project=\"$BILLING_PROJECT\" %s %s",
            shQuote(sprintf("gs://%s/%s", df$bucket, df$gsName)), dest
        ),
        sprintf("curl -fL -o %s %s", dest, shQuote(df$accessUrl))
    )

    c(
        "#!/usr/bin/env bash",
        "set -eu",
        if (any(has_gs)) .billing_project_line(df$billingProject[has_gs]),
        if (n_failed) sprintf("# %d item(s) could not be resolved and are omitted", n_failed),
        commands
    )
}

.billing_project_line <- function(project) {
    project <- project[!is.na(project) & nzchar(project)]
    if (length(project)) {
        sprintf("BILLING_PROJECT=${BILLING_PROJECT:-%s}", shQuote(project[[1L]]))
    } else {
        ": \"${BILLING_PROJECT:?set this to the project that pays for the transfer}\""
    }
}
