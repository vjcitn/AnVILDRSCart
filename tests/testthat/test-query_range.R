# drs_resolve() is mocked to give local copies of the BAM and VCF files
# shipped with Rsamtools and VariantAnnotation, so no network is needed.
# Indexes are downloaded, so they need a file:// URL; data files must not
# have one, as Rsamtools does not accept it
.mock_resolve <- function(files, env = parent.frame()) {
    testthat::local_mocked_bindings(
        drs_resolve = function(id, base_url, backend, uri) {
            tibble::tibble(
                name = basename(files[[id]]), gsName = NA_character_,
                accessUrl = sub("^(/.*[.](bai|tbi))$", "file://\\1", files[[id]])
            )
        },
        .package = "AnVILDRSCart", .env = env
    )
}

.extdata <- function(name, package) system.file("extdata", name, package = package)

test_that("drs_query_range on BAM matches a query of the local file", {
    skip_on_os("windows")
    skip_if_not_installed("GenomicAlignments")
    bam <- .extdata("ex1.bam", "Rsamtools")
    .mock_resolve(list(d = bam, i = paste0(bam, ".bai")))
    ranges <- GenomicRanges::GRanges(c("seq1:1-100", "seq2:500-600"))

    before <- list.files(tempdir())
    result <- drs_query_range("d", "i", ranges, what = "mapq")
    expect_identical(list.files(tempdir()), before)
    expected <- GenomicAlignments::readGAlignments(
        bam, param = Rsamtools::ScanBamParam(which = ranges, what = "mapq")
    )
    expect_gt(length(result), 0)
    expect_true(identical(result, expected))
    expect_error(drs_query_range("d", "i", "chr1:1-100"), "chr1 not in .*seq1, seq2")
})

test_that("drs_query_range on VCF matches a query of the local file", {
    skip_on_os("windows")
    suppressWarnings(skip_if_not_installed("VariantAnnotation"))
    vcf <- .extdata("chr22.vcf.gz", "VariantAnnotation")
    .mock_resolve(list(d = vcf, i = paste0(vcf, ".tbi")))
    ranges <- GenomicRanges::GRanges("22:50300000-50310000")

    result <- drs_query_range("d", "i", ranges)
    expected <- VariantAnnotation::readVcf(
        Rsamtools::TabixFile(vcf), NA_character_,
        param = VariantAnnotation::ScanVcfParam(which = ranges)
    )
    expect_gt(nrow(result), 0)
    expect_equal(rownames(result), rownames(expected))
    expect_error(drs_query_range("d", "i", "chr22:1-100"), "chr22 not in")
})

test_that("drs_query_range rejects unsuitable files before downloading", {
    skip_if_not_installed("GenomicAlignments")
    .mock_resolve(list(bam = "/no/x.bam", cram = "/no/x.cram", tbi = "/no/x.tbi"))
    testthat::local_mocked_bindings(
        .download_index = function(...) stop("download attempted"),
        .package = "AnVILDRSCart"
    )
    expect_error(drs_query_range("cram", "bam", "1:1-2"), "x.cram' is not a .bam")
    expect_error(drs_query_range("bam", "bam", "1:1-2"), "does not end in .bai")
    expect_error(drs_query_range("bam", "tbi", "1:1-2"), "does not end in .bai")
})

test_that("drs_query_range errors do not reveal the access URL", {
    skip_on_os("windows")
    skip_if_not_installed("GenomicAlignments")
    skip_if_not_installed("plumber")
    process <- start_mock_drs_server(port = 4616)
    withr::defer(stop_mock_drs_server(process))
    bai <- paste0(.extdata("ex1.bam", "Rsamtools"), ".bai")
    .mock_resolve(list(
        gone = "/no/secret/x.bam", bai = bai,
        missing = "http://127.0.0.1:4616/secret/x.bai"
    ))
    err <- expect_error(drs_query_range("gone", "missing", "seq1:1-2"), "status 404")
    expect_no_match(conditionMessage(err), "secret")
    err <- expect_error(drs_query_range("gone", "bai", "seq1:1-2"), "could not read")
    expect_no_match(conditionMessage(err), "secret")
})

test_that("drs_query_range keeps the assembly named in a VCF header", {
    skip_on_os("windows")
    suppressWarnings(skip_if_not_installed("VariantAnnotation"))
    plain <- withr::local_tempfile(fileext = ".vcf")
    writeLines(c(
        "##fileformat=VCFv4.2", "##contig=<ID=chr1,length=1000,assembly=GRCh38>",
        "#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO",
        "chr1\t50\ta\tA\tC\t.\tPASS\t.", "chr1\t900\tb\tG\tT\t.\tPASS\t."
    ), plain)
    vcf <- Rsamtools::bgzip(plain, withr::local_tempfile(fileext = ".vcf.gz"))
    tbi <- Rsamtools::indexTabix(vcf, format = "vcf")
    withr::defer(unlink(tbi))
    .mock_resolve(list(d = vcf, i = tbi))
    result <- drs_query_range("d", "i", "chr1:1-100")
    expect_equal(rownames(result), "a")
    expect_equal(
        as.data.frame(VariantAnnotation::header(result)@header$contig)$assembly,
        "GRCh38"
    )
})
