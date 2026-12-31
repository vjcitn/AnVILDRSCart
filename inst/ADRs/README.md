# Architectural Design Records

Numbered, append-only decision log for `AnVILDRSCart`. Each record captures
a decision made during development, the context that forced it, and the
conditions under which it should be considered successful (or revisited).

| ADR | Title | Status |
| --- | --- | --- |
| [0001](0001-backend-agnostic-resolver.md) | Backend-agnostic DRS resolver | Accepted |
| [0002](0002-bundle-handling.md) | Bundle detection and recursive drill-down | Accepted |
| [0003](0003-testing-strategy.md) | Testing strategy: live container + mocked AnVIL | Accepted |
| [0004](0004-shiny-cart-architecture.md) | Shiny shopping-cart application (M2) | Accepted |
| [0005](0005-mock-plumber-server.md) | In-process plumber mock DRS server | Accepted |
| [0006](0006-anvil-catalog-columns.md) | AnVIL catalog metadata and column selection | Accepted |
| [0007](0007-retrieval-script.md) | Signed URLs and the retrieval script | Accepted |
| [0008](0008-transfer-support.md) | Transfer support, verification, and interruption | Proposed |
| [0009](0009-ranged-queries.md) | Ranged query support | Accepted |
