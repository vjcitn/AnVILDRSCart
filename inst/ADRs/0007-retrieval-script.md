# ADR 0007: Signed URLs and the retrieval script

## Status

Accepted (2026-12-31). Implemented and confirmed working in an AnVIL workspace.

Amended (2026-12-31): the script now uses `gcloud storage cp
--billing-project` in place of `gsutil -u ... cp`. Google has announced
that `gsutil` will leave the default Google Cloud CLI installation after
March 2027. The `gsutil` script was confirmed
in the 1000 Genomes and HPRC workspaces, and the `gcloud storage` script
has since been confirmed on AnVIL.

## Context

`AnVILGCP::drs_hub()` returns a signed `accessUrl` along with the
`bucket` and object `name`. These support two ways of getting a file:

- The signed URL works with any HTTP client and needs no Google
  credentials, but it expires.
- `gcloud storage cp` on the bucket path does not expire, but needs
  credentials and, for requester-pays buckets, a paying project
  (`--billing-project`).

Checkout had been putting both on one line of a text panel, so a command
could not be copied without also picking up a file name and a long URL.

The Chrome window AnVIL opens for the app has also been seen not to
deliver `downloadHandler()` files, so a download button cannot be the
only route.

## Decision

- Checkout generates one bash script that fetches the whole cart. It is
  shown in its own panel, holding nothing but the script, and offered by
  a **Download retrieval script** button (`drs_cart_retrieve.sh`) beside
  the manifest button.
- Items with a bucket path use `gcloud storage cp`; others use `curl` on the
  access URL.
- The paying project is a `BILLING_PROJECT` variable at the top of the
  script. It defaults to `AnVILGCP::avworkspace_namespace()` and can be
  overridden from the environment. If no project is known, the script
  stops and asks for one.
- Names and paths come from remote metadata, so all are shell-quoted.
- Files with the same name are saved with a numeric prefix so that none
  is overwritten.
- Unresolved items are omitted, and a comment gives their number.
- Signed URLs keep a separate panel, labelled as expiring.

## Consequences

- For AnVIL items the script stays usable after the signed URLs expire.
  `curl` lines for other sources last only as long as their URLs.
- The script stops at the first failed transfer, and rerunning it starts
  again from the first file.
- Whoever runs the script pays for, and must have access to, the data.

## Open

- A button that runs the transfer on the AnVIL runtime itself, avoiding
  the browser altogether.
- Ranged queries into BAM/CRAM/VCF files using signed URLs, instead of
  copying whole files.

## Success conditions

- The script can be copied from the page, or downloaded, and run
  without editing.
- File names containing quotes, spaces or `$(...)` are passed through
  literally.
- A cart mixing sources yields one working script.
