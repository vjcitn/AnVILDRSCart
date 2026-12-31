# ADR 0009: Ranged query support

## Status

Accepted (2026-12-31). `drs_query_range()` is implemented for BAM and VCF,
and confirmed for both in AnVIL workspaces. CRAM and app support are not
started.

## Context

Often only one gene or region of a BAM, CRAM or VCF is needed. If the
file is indexed, that region can be read over HTTPS without copying the
rest, which reduces time, disk use and the transfer costs of ADR 0008.
The signed URLs from `drs_resolve()` are a natural input.

### Feasibility test (2026-12-31, Rsamtools 2.30.1)

A public 318 MB indexed BAM was queried for a 1 kb region of chromosome
20 with `GenomicAlignments::readGAlignments()`:

- It returned 56 alignments in 2 to 4 seconds.
- It worked with a query string on the URL, as signed URLs have, with the
  index given either as a URL or as a local file.
- With a remote index, the index file was saved into the working
  directory without being asked for.

`drs_query_range()` itself was then run on that BAM and on a public 1000
Genomes VCF, with DRS resolution simulated; each query took 3 to 5 seconds.

In the AnVIL 1000 Genomes workspace, with real signed URLs from
`drs_hub()`, a 10 kb region of chromosome 22 was read from a
tabix-indexed VCF: 271 variants in 3202 samples. That workspace appears to
have no BAM files.

In the AnVIL HPRC workspace, a 1 kb region of chromosome 20 was read from
a BAM in the same way. It returned one alignment, 3.9 Mb long: the file
holds assembled contigs aligned to a reference, not sequencing reads.

CRAM has not been tried.

## Decision

- Provide an exported function, usable without the app:

  ```r
  drs_query_range(uri, index_uri, ranges, backend = "anvil",
    base_url = NULL, ...)
  ```

  `uri` and `index_uri` are DRS URIs, and `ranges` is a `GRanges` or text
  such as `"chr20:1-1000"`. Other arguments go to `ScanBamParam()` or
  `ScanVcfParam()`.
- **The index is resolved separately.** A signature covers one object, so
  adding `.bai` to a signed data URL does not give a valid index URL.
- **Resolve at the time of the query,** since signed URLs expire.
- **Download the index to a temporary directory** and pass the local
  path, which keeps the working directory clean.
- **Return standard Bioconductor objects:** `GAlignments` for BAM, `VCF`
  for VCF.
- **BAM first,** then bgzipped VCF with a tabix index, then CRAM, which
  also needs a matching reference genome.
- Check sequence names against the file header, and fail with a message
  showing both styles when they do not match (`20` and `chr20`).
- Check that the index is named like one before downloading it, so that
  a data file given by mistake is not fetched whole.
- Leave access URLs out of the function's error messages, since a signed
  URL grants access to the data.
- `Rsamtools`, `GenomicAlignments`, `GenomicRanges` and
  `VariantAnnotation` go in Suggests, so the cart stays light to install.

App support comes later, once the function has proved itself.

## Consequences

- Ranged reads still transfer data and may still be billed. Many
  scattered ranges can cost more time than copying the file.
- Whole records are returned, so a small range can bring back very long
  alignments, as in the HPRC test.
- The function works in scripts and notebooks as well as in the app.
- Reference assembly matters: the same coordinates mean different places
  in GRCh38 and CHM13. The `reference_assembly` metadata of ADR 0006
  should be shown to the user, not used to convert anything.

## Open

- How to find the index for a file. Candidates are a matching name in
  `anvil_file` (`x.bam.bai` or `x.bai` for `x.bam`) or a link in another
  table. Until this is settled the caller supplies `index_uri`.
- Whether signed URLs from `drs_hub()` allow ranged reads on
  requester-pays buckets, and which project is billed.
- Whether other formats, such as indexed FASTA or bigWig, are worth
  adding.

## Success conditions

- A region of a BAM in an AnVIL workspace is returned from its DRS URI
  without the BAM being copied.
- The result equals the same query on a full local copy.
- A missing index, an unreadable data URL and mismatched sequence names
  each give a distinct, readable error.
