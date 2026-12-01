# AnVILDRSCart

A backend-agnostic R client and Shiny "shopping cart" app for browsing,
selecting, and resolving/downloading GA4GH Data Repository Service (DRS)
objects — against either a generic DRS server (e.g. the
`ga4gh-starter-kit-drs` reference implementation) or the Broad DRS Hub
used by AnVIL (`AnVILGCP::drs_hub()`).

Architectural decisions and the implementation plan are recorded as
numbered ADRs in [`inst/ADRs/`](inst/ADRs/README.md):

1. [Backend-agnostic DRS resolver](inst/ADRs/0001-backend-agnostic-resolver.md)
2. [Bundle detection and recursive drill-down](inst/ADRs/0002-bundle-handling.md)
3. [Testing strategy: live container + mocked AnVIL](inst/ADRs/0003-testing-strategy.md)
4. [Shiny shopping-cart application](inst/ADRs/0004-shiny-cart-architecture.md)
5. [In-process plumber mock DRS server](inst/ADRs/0005-mock-plumber-server.md)

## Status

M1 (resolver layer, bundle handling, mock server) and M2 (the Shiny
shopping-cart app: catalog browsing, bundle drill-down, cart, checkout)
are implemented and tested, including headless `shiny::testServer()`
module tests run against the ADR 0005 mock server. `R CMD check` passes
with 0 errors/warnings/notes.

Launch the app with:

```r
AnVILDRSCart::run_cart_app()
```

Run this from RStudio (so it opens in the Viewer pane), not by launching
an external browser against it. The "Download manifest (CSV)" button on
the Checkout tab is a standard `shiny::downloadHandler()`; on at least
one managed/institutional Mac setup, downloading it in an external
browser (Chrome) failed with a generic "Unknown server error" — almost
certainly browser extension or endpoint-security interference with a
download from a `127.0.0.1` dev server, not an app bug (the identical
request succeeded cleanly in a clean headless-Chrome test). The same
download works fine via RStudio's Viewer.

On AnVIL, the app is presented inside a spawned, kiosk-mode Chrome that
cannot deliver file downloads to the user at all, so the manifest
download button is unusable there. The Checkout tab also renders each
resolved item's access URL as selectable plain text (below the manifest
download button), which the user can copy and use locally (e.g. with
`curl`/`wget`) regardless of whether the surrounding browser can save
files.

On a real AnVIL workspace, the "anvil" catalog source is populated from
the current workspace's own `anvil_file` data table
(`AnVILGCP::avtable("anvil_file")`'s `pfb:drs_uri`/`pfb:file_name`/
`pfb:file_size` columns -- the same table `AnVIL::avtables()` lists),
falling back to a few hardcoded example `drs://` URIs when no workspace
is reachable (e.g. local development). Each anvil item's resolved
access URL comes from `AnVILGCP::drs_hub()` as a signed URL, but the
Checkout tab's plain-text panel also includes the underlying GCS
`bucket`/object path as a ready-to-run `gsutil -u <billing project> cp
gs://<bucket>/<name> .` line -- the billing project is read
automatically from the current workspace
(`AnVILGCP::avworkspace_namespace()`) -- for cases (e.g. large files or
requester-pays buckets) where `gsutil cp` is preferable to fetching the
signed URL directly.

## Development

```r
devtools::load_all(".")
devtools::test(".")
devtools::check(".")
```

Tests against the `starterkit` backend run live against a
`ga4gh-starter-kit-drs` Docker container when one is reachable at
`localhost:4500`, and otherwise (or always, for the mock-server tests)
against the in-process `plumber` mock described in ADR 0005 — no Docker
required for the latter.
