# ADR 0001: Backend-agnostic DRS resolver

## Status

Accepted (implemented in `R/drs_client.R`, M1).

## Context

The app must resolve DRS objects to fetchable URLs against two protocol
shapes that are not interchangeable:

- **Generic GA4GH DRS 1.1** (e.g. `ga4gh-starter-kit-drs`, used for local
  development against a Docker container on `localhost:4500`): a two-hop
  flow — `GET /ga4gh/drs/v1/objects/{id}` returns metadata including
  `access_methods[]`, each either carrying an inline `access_url` or an
  `access_id` that must be exchanged via a second call,
  `GET /ga4gh/drs/v1/objects/{id}/access/{access_id}`.
- **Broad DRS Hub** (`AnVILGCP::drs_hub()`), the path to real AnVIL data:
  a one-hop flow — POST a full `drs://...` URI plus a `gcloud_access_token`
  to the Hub, which performs resolution server-side and returns an
  `accessUrl` directly. This requires GCP auth and is unusable in a local,
  unauthenticated dev loop.

`AnVILGCP::drs_hub()` cannot be pointed at the local starter-kit container
(it always targets `https://drshub.dsde-prod.broadinstitute.org` and
requires a token), so it could not be the sole resolution path during
development. A generic, protocol-level client was needed as well.

## Decision

Implement two independent resolution paths behind one dispatcher:

- `drs_get_object(id, base_url)`, `drs_get_access_url(id, access_id,
  base_url)`, `drs_resolve_access(object, base_url)` — generic GA4GH DRS
  client, parameterized by `base_url`, with no AnVIL/GCP dependency.
- `drs_resolve(id, base_url, backend, uri)` — single entry point for
  application code. `backend = "starterkit"` drives the generic client;
  `backend = "anvil"` delegates to `AnVILGCP::drs_hub(uri)` (loaded via
  `requireNamespace()`, kept as a `Suggests` dependency, not `Imports`).

Both paths are normalized to the same return shape: a one-row tibble with
columns `id`, `name`, `size`, `accessUrl`, `backend`. Application code
(the future Shiny cart) is written once against this shape and never
branches on backend itself.

## Consequences

- The cart/checkout UI can be built and tested entirely against the local
  container, then pointed at AnVIL later by changing one argument
  (`backend`), not by rewriting call sites.
- `AnVILGCP` stays a `Suggests`, not a hard dependency — the package
  installs and the starter-kit path works even where `AnVILGCP` (and its
  GCP tooling) is unavailable.
- Two resolution code paths must each be kept correct; see ADR 0003 for
  how each is tested without requiring GCP credentials in CI/dev.

## Success conditions

- `drs_resolve(..., backend = "starterkit")` and
  `drs_resolve(..., backend = "anvil")` both return a tibble with the
  same column names and types.
- Swapping `backend` (and the corresponding `base_url`/`uri` argument) is
  the only change needed to move the cart from local testing to AnVIL.
- No application code outside `drs_client.R` ever calls
  `AnVILGCP::drs_hub()` or the starter-kit HTTP endpoints directly.
