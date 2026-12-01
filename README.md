# AnVILDRSCart

A backend-agnostic R client for the GA4GH Data Repository Service (DRS)
protocol, plus (forthcoming) a Shiny "shopping cart" app for browsing,
selecting, and resolving/downloading DRS objects — against either a
generic DRS server (e.g. the `ga4gh-starter-kit-drs` reference
implementation) or the Broad DRS Hub used by AnVIL
(`AnVILGCP::drs_hub()`).

Architectural decisions and the implementation plan are recorded as
numbered ADRs in [`inst/ADRs/`](inst/ADRs/README.md):

1. [Backend-agnostic DRS resolver](inst/ADRs/0001-backend-agnostic-resolver.md)
2. [Bundle detection and recursive drill-down](inst/ADRs/0002-bundle-handling.md)
3. [Testing strategy: live container + mocked AnVIL](inst/ADRs/0003-testing-strategy.md)
4. [Shiny shopping-cart application (M2, proposed)](inst/ADRs/0004-shiny-cart-architecture.md)
5. [In-process plumber mock DRS server](inst/ADRs/0005-mock-plumber-server.md)

## Status

M1 (resolver layer, bundle handling, mock server) is implemented and
tested. M2 (the Shiny app itself) has not yet been built.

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
