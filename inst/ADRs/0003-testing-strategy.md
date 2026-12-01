# ADR 0003: Testing strategy — live container + mocked AnVIL

## Status

Accepted (implemented in `tests/testthat/test-drs_client.R`, M1).

## Context

The two resolution backends (ADR 0001) have asymmetric testability:

- The **starterkit** path can be exercised end-to-end against a real,
  locally-running `ga4gh-starter-kit-drs` Docker container
  (`docker run -d --rm --name starter-kit-drs -p 4500:4500 -p 4501:4501
  ga4gh/ga4gh-starter-kit-drs:0.2.1`). No credentials are required.
- The **anvil** path (`AnVILGCP::drs_hub()`) requires a live
  `gcloud_access_token` and network access to Broad's DRS Hub. Neither
  is available in this dev environment, and should not be a prerequisite
  for running the test suite at all.

A naive approach of only testing the starterkit path would leave the
`drs_resolve(backend = "anvil")` dispatch logic (URI forwarding, response
reshaping into the common tibble schema) completely unverified.

Observed in practice: the starter-kit server mints a **new `access_id`
on every `GET /objects/{id}` call** — it is an ephemeral token for the
immediately following access hop, not a stable identifier. An early
version of the test suite hardcoded an `access_id` captured from a prior
manual `curl`/`wget` session and failed on the next run. Tests must
always re-fetch the object to obtain a current `access_id`, never cache
one across calls.

## Decision

- **starterkit tests**: run against the real container, gated by a
  `.skip_unless_starterkit_running()` helper that does a short-timeout
  `GET /ga4gh/drs/v1/service-info` probe and calls `testthat::skip()` if
  unreachable. This means `R CMD check` passes cleanly on a machine
  without the container running, but exercises nothing in that case —
  a known, accepted gap (see Consequences).
- **anvil tests**: use `testthat::local_mocked_bindings(drs_hub = ...,
  .package = "AnVILGCP")` to replace `AnVILGCP::drs_hub()` with a stub
  returning a fixed tibble, requiring no token or network access. The
  test asserts (a) the full `drs://` URI, not the bare id, is forwarded
  to `drs_hub()`, and (b) the stub's response is correctly reshaped into
  the common `id`/`name`/`size`/`accessUrl`/`backend` schema.
- Bundle fixture tests always re-fetch objects rather than reusing
  captured `access_id`/metadata across test cases, per the ephemeral-id
  finding above.

## Consequences

- A contributor or CI runner without Docker/the container running gets
  a "green" but largely untested `R CMD check` for the starterkit path.
  This is accepted for now because the container is cheap to start
  locally; it should be revisited (e.g. a CI step that starts the
  container) before this package is relied on outside local dev.
- The anvil path's *dispatch wiring* is verified without credentials,
  but the real `AnVILGCP::drs_hub()` network call itself is never
  exercised by this suite — an integration smoke test against a real
  AnVIL workspace remains a manual/separate step.

## Success conditions

- `devtools::check()` reports 0 errors/warnings/notes both with and
  without the starter-kit container running (skipped vs. executed).
- No test hardcodes a starter-kit `access_id` captured from a previous
  run.
- The anvil mock test fails if `drs_resolve()` ever passes the bare id
  instead of the full `drs://` URI to `drs_hub()`, or if the response
  reshaping drops/renames a column.
