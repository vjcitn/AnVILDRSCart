.resolved_row <- function(...) {
    row <- list(
        id = "x", name = "f.txt", size = 1, accessUrl = "https://h/f?a=1&b=2",
        backend = "starterkit", bucket = NA_character_, gsName = NA_character_,
        billingProject = NA_character_
    )
    as.data.frame(utils::modifyList(row, list(...)), stringsAsFactors = FALSE)
}

.run_script <- function(df, env = character()) {
    dir <- withr::local_tempdir()
    for (tool in c("gcloud", "curl")) {
        path <- file.path(dir, tool)
        writeLines(c("#!/bin/sh", sprintf("printf '%%s|' %s \"$@\"; echo", tool)), path)
        Sys.chmod(path, "755")
    }
    script <- file.path(dir, "s.sh")
    writeLines(.retrieval_script(df), script)
    withr::local_path(dir)
    suppressWarnings(system2("bash", script, stdout = TRUE, stderr = TRUE, env = env))
}

test_that("retrieval script runs gcloud or curl with correctly quoted arguments", {
    skip_on_os("windows")
    df <- rbind(
        .resolved_row(),
        .resolved_row(bucket = "b", gsName = "p/it's $(id).bam", billingProject = "proj"),
        .resolved_row(bucket = "b", gsName = "q/it's $(id).bam", billingProject = "proj")
    )
    expect_equal(.run_script(df, "BILLING_PROJECT="), c(
        "curl|-fL|-o|./f.txt|https://h/f?a=1&b=2|",
        "gcloud|storage|cp|--billing-project=proj|gs://b/p/it's $(id).bam|./it's $(id).bam|",
        "gcloud|storage|cp|--billing-project=proj|gs://b/q/it's $(id).bam|./2_it's $(id).bam|"
    ))
    expect_match(.run_script(df, "BILLING_PROJECT=mine")[[2]], "--billing-project=mine|", fixed = TRUE)
})

test_that("retrieval script demands a billing project when none is known", {
    skip_on_os("windows")
    out <- .run_script(.resolved_row(bucket = "b", gsName = "f"), "BILLING_PROJECT=")
    expect_match(paste(out, collapse = " "), "project that pays")
    expect_no_match(paste(out, collapse = " "), "gcloud|", fixed = TRUE)
})

test_that("retrieval script omits and counts unresolved items", {
    script <- .retrieval_script(.resolved_row(accessUrl = NA_character_))
    expect_match(script, "1 item(s) could not be resolved", fixed = TRUE, all = FALSE)
    expect_no_match(script, "curl|gcloud")
})
