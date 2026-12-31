#' @name drs_query_range
#'
#' @title Read genomic ranges from a remote BAM or VCF file by DRS id
#'
#' @description Resolves a file and its index with [drs_resolve()] and
#'   reads only the requested ranges over HTTPS, without copying the whole
#'   file. The index is downloaded to a temporary file that is removed
#'   afterwards. See `inst/ADRs/0009-ranged-queries.md`.
#'
#' @details The file type is taken from the resolved file name: `.bam`, or
#'   `.vcf.gz`/`.vcf.bgz`. CRAM is not supported yet.
#'
#'   Ranges must use the file's own sequence names (`20` or `chr20`) and
#'   be in the coordinates of its reference assembly; neither is converted.
#'   A record overlapping several ranges is returned once for each, so
#'   apply `GenomicRanges::reduce()` first if the ranges overlap.
#'
#'   Data read this way may still be billed, in proportion to its volume.
#'
#' @param uri,index_uri `character(1)` identifying the data file and its
#'   index (`.bai`, `.tbi` or `.csi`): full `drs://` URIs for
#'   `backend = "anvil"`, bare DRS ids for `backend = "starterkit"`.
#'
#' @param ranges a `GRanges`, or a character vector such as
#'   `"chr20:10000000-10001000"`.
#'
#' @param backend `character(1)`, `"anvil"` or `"starterkit"`.
#'
#' @param base_url `character(1)` root URL of the DRS server, required for
#'   `backend = "starterkit"`.
#'
#' @param ... further arguments to `Rsamtools::ScanBamParam()` (e.g.
#'   `what`, `mapqFilter`) for BAM, or `VariantAnnotation::ScanVcfParam()`
#'   (e.g. `samples`, `info`, `geno`) for VCF.
#'
#' @return A `GAlignments` object for BAM, or a `VCF` object for VCF.
#'
#' @examples
#' # Runs only in an interactive session in an AnVIL workspace whose
#' # 'anvil_file' table lists tabix-indexed VCF files, such as the 1000
#' # Genomes workspace. The data read may be billed to the workspace.
#' in_workspace <- interactive() &&
#'     requireNamespace("AnVILGCP", quietly = TRUE) &&
#'     requireNamespace("GCPtools", quietly = TRUE) &&
#'     requireNamespace("VariantAnnotation", quietly = TRUE) &&
#'     GCPtools::gcloud_exists() &&
#'     isTRUE(tryCatch(
#'         "anvil_file" %in% AnVILGCP::avtables()$table,
#'         error = function(e) FALSE
#'     ))
#' if (in_workspace) {
#'     files <- AnVILGCP::avtable("anvil_file")
#'     name <- files[["pfb:file_name"]]
#'     uri <- files[["pfb:drs_uri"]]
#'     # pair each VCF with its index, any chr22 files first
#'     index <- match(paste0(name, ".tbi"), name)
#'     vcfs <- which(grepl("\\.vcf\\.gz$", name) & !is.na(index))
#'     vcfs <- vcfs[order(!grepl("chr22", name[vcfs]))]
#'     if (length(vcfs)) {
#'         i <- vcfs[1]
#'         drs_query_range(
#'             uri[i], uri[index[i]], "chr22:20000000-20010000"
#'         )
#'     }
#' }
#' @export
drs_query_range <- function(uri, index_uri, ranges,
    backend = c("anvil", "starterkit"), base_url = NULL, ...) {
    backend <- match.arg(backend)
    .require_for_query("GenomicRanges")
    ranges <- GenomicRanges::GRanges(ranges)
    if (!length(ranges)) {
        stop("drs_query_range: 'ranges' is empty", call. = FALSE)
    }

    data <- .resolve_for_query(uri, base_url, backend)
    type <- .query_file_type(data$name)
    .require_for_query(
        if (type == "BAM") c("Rsamtools", "GenomicAlignments")
        else c("Rsamtools", "VariantAnnotation")
    )
    index <- .resolve_for_query(index_uri, base_url, backend)
    # checked before fetching: a data file given by mistake could be huge
    index_ext <- .query_index_extension(index$name, type)
    index_file <- tempfile(fileext = index_ext)
    on.exit(unlink(index_file), add = TRUE)
    .download_index(index$accessUrl, index_file)

    if (type == "BAM") {
        .query_bam(data, index_file, ranges, ...)
    } else {
        .query_vcf(data, index_file, ranges, ...)
    }
}

.require_for_query <- function(packages) {
    ok <- vapply(packages, requireNamespace, logical(1), quietly = TRUE)
    if (!all(ok)) {
        stop(
            "drs_query_range: please install ",
            paste(packages[!ok], collapse = ", "), call. = FALSE
        )
    }
}

.resolve_for_query <- function(uri, base_url, backend) {
    resolved <- drs_resolve(uri, base_url = base_url, backend = backend, uri = uri)
    if (!isTRUE(nzchar(resolved$accessUrl)) || is.na(resolved$accessUrl)) {
        stop("drs_query_range: no access URL was returned for ", uri, call. = FALSE)
    }
    if (is.na(resolved$name) && !is.na(resolved$gsName)) {
        resolved$name <- basename(resolved$gsName)
    }
    resolved
}

.query_file_type <- function(name) {
    if (grepl("\\.bam$", name, ignore.case = TRUE)) {
        "BAM"
    } else if (grepl("\\.vcf\\.(gz|bgz)$", name, ignore.case = TRUE)) {
        "VCF"
    } else {
        stop(
            "drs_query_range: '", name, "' is not a .bam or .vcf.gz file",
            call. = FALSE
        )
    }
}

.query_index_extension <- function(name, type) {
    allowed <- if (type == "BAM") c(".bai", ".csi") else c(".tbi", ".csi")
    hit <- allowed[endsWith(tolower(name), allowed)]
    if (!isTRUE(length(hit) == 1L)) {
        stop(
            "drs_query_range: index '", name, "' does not end in ",
            paste(allowed, collapse = " or "), ", as needed for ", type,
            call. = FALSE
        )
    }
    hit
}

# Signed URLs grant access to the data, so messages here omit them.
.download_index <- function(url, path) {
    code <- tryCatch(
        status_code(GET(url, httr::write_disk(path, overwrite = TRUE))),
        error = function(e) {
            stop("drs_query_range: could not download the index", call. = FALSE)
        }
    )
    if (code >= 300) {
        stop(
            "drs_query_range: downloading the index failed with status ", code,
            call. = FALSE
        )
    }
}

.read_remote <- function(expr, name) {
    tryCatch(expr, error = function(e) {
        stop(
            "drs_query_range: could not read '", name, "' remotely; its access ",
            "URL may have expired, or its index may not match", call. = FALSE
        )
    })
}

.check_seqnames <- function(ranges, available, name) {
    wanted <- unique(as.character(GenomicRanges::seqnames(ranges)))
    missing <- setdiff(wanted, available)
    if (length(missing)) {
        stop(
            "drs_query_range: sequence(s) ", paste(missing, collapse = ", "),
            " not in '", name, "', which has ",
            paste(utils::head(available, 5L), collapse = ", "),
            if (length(available) > 5L) ", ...", call. = FALSE
        )
    }
}

.query_bam <- function(data, index_file, ranges, ...) {
    param <- Rsamtools::ScanBamParam(which = ranges, ...)
    # left unopened, so each call opens afresh: a second ranged read of an
    # already open BamFile returns no records
    bam <- Rsamtools::BamFile(data$accessUrl, index = index_file)
    header <- .read_remote(Rsamtools::scanBamHeader(bam), data$name)
    .check_seqnames(ranges, names(header$targets), data$name)
    .read_remote(GenomicAlignments::readGAlignments(bam, param = param), data$name)
}

.query_vcf <- function(data, index_file, ranges, ...) {
    param <- VariantAnnotation::ScanVcfParam(which = ranges, ...)
    vcf <- .read_remote(
        Rsamtools::TabixFile(data$accessUrl, index = index_file), data$name
    )
    header <- .read_remote(Rsamtools::headerTabix(vcf), data$name)
    .check_seqnames(ranges, header$seqnames, data$name)
    # readVcf() takes the genome from the header's contig lines, and fails
    # when a queried sequence has none unless a genome is given
    contig_lines <- grep("^##contig=", header$header, value = TRUE)
    contigs <- sub(".*[<,]ID=([^,>]+).*", "\\1", contig_lines)
    wanted <- as.character(GenomicRanges::seqnames(ranges))
    .read_remote(
        if (all(wanted %in% contigs)) {
            VariantAnnotation::readVcf(vcf, param = param)
        } else {
            VariantAnnotation::readVcf(vcf, NA_character_, param = param)
        },
        data$name
    )
}
