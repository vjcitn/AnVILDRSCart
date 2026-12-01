# ADR 0005: In-process plumber mock DRS server

## Status

Accepted (implemented: `inst/mockserver/plumber.R`, `R/mock_server.R`,
`inst/mockserver/fixtures/`, `inst/mockserver/content/`,
`tests/testthat/test-mock_server.R`).

## Context

ADR 0003 accepted that the "starterkit" backend's tests only run against
a real `ga4gh-starter-kit-drs` Docker container, skipping otherwise. That
is a real gap in an AnVIL/Terra interactive session: the interactive
environment is itself already a container, Docker-in-Docker is not
available, and access to the real DRS services that *are* reachable from
there is limited (not something to point ad hoc test fixtures or demos
at). Two needs follow from this, with different requirements:

1. **Automated tests** need deterministic, offline resolver behavior —
   no real network dependency at all would be ideal.
2. **Interactive demos of the Shiny cart** need an actual listening HTTP
   endpoint, because `base_url` is a real argument the app passes
   around and exercises with real `httr::GET()` calls — a call-level
   mock (e.g. intercepting `httr` itself) would not demonstrate the app
   as it will actually run.

Need (2) is the binding constraint: it rules out a pure call-interception
approach (e.g. `httptest2`-style fixture replay with no real server) as
the *only* mechanism, even though that would be simplest for (1) alone.

## Decision

Build a small, real HTTP server that needs no Docker:

- **Fixtures** (`inst/mockserver/fixtures/*.json`): the raw JSON text of
  `GET /ga4gh/drs/v1/objects/{id}` responses, captured verbatim from a
  real starter-kit container for the full tree rooted at the quickstart
  bundle `b8cd0667-2c33-4c9f-967b-161b905932c9` (dataset bundle → 4
  family bundles → 18 individual leaf phenopackets — the same nested
  structure documented in ADR 0002). 23 files, captured by walking
  `contents` recursively and writing each response's raw text unmodified.
- **Content** (`inst/mockserver/content/<id>`): the actual resolved
  bytes for each of the 18 leaf objects, fetched through the real
  container's access-id hop at capture time, so the mock can serve
  byte-identical downloads (verified: the Cao-family phenopacket leaf
  serves exactly 4257 bytes, matching the original manual
  `wget`/transcript from before this project started).
- **Router** (`inst/mockserver/plumber.R`): a `plumber` API implementing
  only the three endpoints the client layer uses —
  `GET /ga4gh/drs/v1/service-info`, `GET /ga4gh/drs/v1/objects/{id}`,
  `GET /ga4gh/drs/v1/objects/{id}/access/{access_id}` — plus
  `GET /ga4gh/drs/v1/stream/{id}/{access_id}` to serve the captured
  bytes. Bundle fixtures are served as-is (static `contents`). For leaf
  fixtures, any access method *without* an inline `access_url` (i.e. the
  `https` method) gets a freshly minted random `access_id` on every
  request, recorded in an in-memory `access_id -> object id` map,
  reproducing the ephemeral-token behavior noted in ADR 0003. Inline
  methods (e.g. the fixture's `s3` entries) are left untouched, matching
  observed real-server behavior.
- **Launcher** (`R/mock_server.R`): `start_mock_drs_server(port =
  4600, fixture_dir, content_dir)` runs the router in a background
  process via `callr::r_bg()` (no Docker, just another R process in the
  same container), polls `/service-info` until reachable or a timeout,
  and returns the `callr` process handle. `stop_mock_drs_server(process)`
  kills it. Fixture/content directories default to
  `system.file("mockserver/...", package = "AnVILDRSCart")`, which
  resolves correctly under both `library()` and `devtools::load_all()`.
  `callr` and `plumber` are `Suggests`, not `Imports` — the resolver
  layer itself has no dependency on this infrastructure.
- **Tests** (`test-mock_server.R`) exercise the same scenarios ADR 0003
  covers against the real container — leaf resolution and byte-for-byte
  download, access_id rotation on refetch, 3-level bundle drill-down,
  404 on an unknown id and on an access_id reused against the wrong
  object id — but require no Docker, so they run unconditionally
  wherever `plumber`/`callr` are installed (skipped otherwise).

## Consequences

- The mock is not a full DRS implementation and is not meant to be: it
  only covers the request shapes `drs_client.R` actually makes. Any new
  resolver capability (e.g. checksum verification, a different access
  method type) needs a matching addition to `plumber.R` and, likely, a
  freshly captured fixture.
- Old `access_id`s are never invalidated once minted (the in-memory map
  only grows for the life of the process), unlike a real server which
  presumably expires them. This is a deliberate simplification — tests
  only assert that a *fresh* id differs from a *prior* one and that an
  id is rejected when used against the *wrong object id*, not that it
  expires with time.
- Fixture capture is a manual, one-time script (not part of the package
  or its test suite) run against the real container; if the starter-kit
  quickstart's sample data ever changes, fixtures must be recaptured by
  hand. They are static test/demo data, not live-synced.
- Running both the real container (port 4500) and the mock (default
  port 4600) side by side is supported and was used to validate the
  mock's behavior against the real server during development.

## Success conditions

- `start_mock_drs_server()` requires no Docker and succeeds inside a
  container that cannot itself run Docker (the AnVIL/Terra constraint
  motivating this ADR).
- Resolving the Cao-family leaf object through the mock yields the
  exact byte count (4257) observed from the real container in this
  project's first manual test.
- The full nested bundle fixture tree (dataset → family → individual,
  3 levels) is drillable through the mock using the same
  `drs_is_bundle()` / `drs_bundle_contents()` calls used against the
  real container, with no code path distinguishing "real" from "mock."
- `drs_resolve(..., backend = "starterkit")` against the mock's
  `base_url` returns the same schema as against the real container.
- The mock-server test file passes with the real container stopped.
