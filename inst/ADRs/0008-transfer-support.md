# ADR 0008: Transfer support, verification, and interruption

## Status

Proposed (2026-12-31). Not implemented.

## Context

ADR 0007 gives the user a script to run elsewhere. On AnVIL it would be
simpler to press a button and have the files arrive on the machine
running R. That raises three concerns:

- **Cost.** Transfers from requester-pays buckets are billed to the
  user's project by volume, and one click could start a very large one.
- **Blocking.** `GCPtools::gsutil_cp()` does not return until the copy
  ends. Called from the app it would freeze the interface, including any
  cancel button.
- **Partial results.** A stopped transfer leaves files behind, and must
  not leave anything that looks complete but is not.

### Feasibility test (2026-12-31, macOS)

A 3.0 GiB public file was copied with `gsutil cp`, started by
`processx::process$new()` and stopped by `kill_tree()`:

- R stayed free during the copy, and the kill call returned in 0.02 s.
- The final file name never appeared. Partial data was in
  `<name>_.gstmp`, 40 MB at the time of the kill.
- Repeating the same command resumed from the partial file.

`gsutil` will leave the default Google Cloud CLI installation after March
2027, so the test was repeated with `gcloud storage cp` (SDK 458.0.1). It
also stopped when killed, left only `<name>_.gstmp`, and resumed when
rerun. One difference matters: the partial file is given nearly its full
size at once (3050 MB, with about 63 MB on disk), so **file size does not
measure progress**.

This has not been tried on an AnVIL machine or a requester-pays bucket.

## Decision

**Transfer**

- Run `gcloud storage cp` as a background process through `processx`, one file at a
  time, polled by the app. `processx` becomes a dependency.
- Reuse the bucket path, billing project and unique local names of ADR
  0007, so that the button and the script fetch the same files.
- Start with items that have a bucket path. Others stay script-only.

**Verification before starting**

- The transfer button opens a confirmation dialog and starts nothing.
- The dialog shows the number of files, the total size, the project to be
  billed, the destination, and its free space. Files of unknown size are
  counted separately, not treated as zero.
- It says that charges may apply, without giving an amount: that depends
  on the bucket's and the machine's locations and on current prices.
- Transfer is refused if the known total exceeds the free space.
- Above a size threshold, the user must type the total size to confirm.

**Interruption**

- A Cancel button is available throughout. It kills the process tree and
  drops the files still waiting.
- Completed files are kept, and the interrupted file is reported as
  incomplete. Its partial data is kept so the transfer can resume, with
  an option to delete it.

**Verification after finishing**

- A file is reported complete only if `gcloud` exits with status 0, the
  file is present under its final name, and its size matches the resolved
  size.

## Consequences

- Cancelling limits further charges. It does not undo charges for data
  already sent.
- Files land on the machine running R. On AnVIL they use its disk, and
  still have to be copied to a bucket to outlive it.
- Tests can put a stand-in `gcloud` on the `PATH`, as the ADR 0007 tests
  do, to cover slow, failing and cancelled transfers without a network.

## Open

- How to show progress within a file, given that its size is misleading.
  Counting finished files is the fallback.
- Whether a transfer should survive the browser window closing. Stopping
  is safer for cost; continuing is kinder to long transfers.
- The size threshold for typed confirmation.
- Whether the workspace bucket should be offered as a destination. A
  bucket-to-bucket copy avoids the local disk.
- Whether bucket location can be read with a typical user's permissions,
  which would allow a warning about cross-region transfers.

## Success conditions

- No transfer starts without a confirmation showing size and payer.
- Cancel leaves no transfer process running, and the app responds
  throughout.
- An interrupted file is never presented as complete.
- On AnVIL, a requester-pays file can be transferred, cancelled and
  resumed.
