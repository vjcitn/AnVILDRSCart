# ADR 0009: Ranged query support

## Status

Proposed (2026-12-31). Not implemented.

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

Real signed URLs, CRAM and VCF have not been tried.

## Decision

- Provide an exported function, usable without the app:

  ```r
  drs_query_range(uri, index_uri, ranges, backend = "anvil", ...)
  ```

  `uri` and `index_uri` are DRS URIs, and `ranges` is a `GRanges`.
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
- `Rsamtools`, `GenomicAlignments`, `GenomicRanges` and
  `VariantAnnotation` go in Suggests, so the cart stays light to install.

App support comes later, once the function has proved itself.

## Consequences

- Ranged reads still transfer data and may still be billed. Many
  scattered ranges can cost more time than copying the file.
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
- A missing index, an expired URL and mismatched sequence names each give
  a distinct, readable error.
