# ADR 0004: Shiny shopping-cart application (M2)

## Status

Accepted, implemented. The plan and success conditions below were fixed
*before* writing app code, per ADR 0001/0002's constraints, and
approved for implementation on 2026-12-01.

## Context

With the resolver layer (ADR 0001) and bundle handling (ADR 0002) in
place and tested (ADR 0003), the next milestone is a Shiny application
that lets a user browse a catalog of DRS objects, collect items in a
cart, drill into bundles to reach leaf objects, and resolve/download the
full cart at checkout. It must work unmodified against either backend.

Key constraints carried forward from prior ADRs:

- The cart may only ever contain **leaf** object ids (`drs_is_bundle() ==
  FALSE`), per ADR 0002.
- Bundle nesting depth is unbounded; the drill-down UI cannot assume one
  flat level.
- The user must be able to probe a candidate's metadata (name, size,
  checksum, mime type) *before* deciding to add it to the cart — this is
  a product requirement, not just a resolver capability.
- Backend selection (`starterkit` vs `anvil`) must be a single switch
  that does not change any other call site (ADR 0001).

## Decision

Structure the app as Shiny modules, each owning one reactive concern:

- **`mod_catalog`**: renders the top-level seed catalog (ids from the
  GA4GH starter-kit quickstart page) as a table. Each row's metadata is
  fetched via `drs_get_object()` and tagged with `drs_is_bundle()`.
  - Leaf rows: an "Add to cart" action.
  - Bundle rows: no direct add; selecting the row hands off to
    `mod_bundle_picker`.
- **`mod_bundle_picker`**: given a bundle's metadata, renders a
  `selectInput` (or equivalent) built from `drs_bundle_contents()`,
  labeled by child `name`. Selecting a child triggers
  `drs_get_object(child_id)` and renders its metadata in a preview pane.
  - If the selected child is itself a bundle, the module recurses:
    replace/stack another `selectInput` at the next level, rather than
    assuming the first level reaches leaves.
  - "Add to cart" is enabled only once drill-down reaches a leaf object.
- **`mod_cart`**: a `reactiveVal` data.frame of leaf items (id, name,
  size, backend-relevant fields). Supports remove-item and shows a
  running count/total size. No HTTP calls originate here — it only
  stores what `mod_catalog`/`mod_bundle_picker` have already probed.
- **`mod_checkout`**: iterates the cart, calling `drs_resolve()` per
  item with the app's current backend/base_url (or per-item `uri` for
  anvil), and renders either direct download links or a generated
  manifest (CSV/JSON of id → accessUrl) for `wget -i`/`curl` batch
  download.
- **Backend selector**: a single top-level input (radio/select) choosing
  `starterkit` (with a `base_url` text input, defaulting to
  `http://localhost:4500`) vs. `anvil` (gated behind
  `GCPtools::gcloud_exists()`, per the M2 note that `drs_hub()` needs a
  live token). This value flows into `mod_catalog` and `mod_checkout`
  only — no other module reads it.

State is session-scoped (`reactiveVal`); no database or persistence
layer in this milestone.

## Consequences

- `mod_bundle_picker` is the one genuinely recursive piece of UI; it
  will likely be implemented as a module that can instantiate itself
  (via `insertUI`/dynamic `callModule` with fresh namespaces) rather
  than a fixed-depth set of static inputs.
- Because metadata probing (`drs_get_object()`) is cheap and
  side-effect-free, it can be called freely on every drill-down step
  without a separate "preview" endpoint — reusing ADR 0001/0002's client
  as-is, no new resolver functions needed for M2.
- Anvil-backend checkout cannot be manually tested end-to-end in this
  dev environment (no gcloud token); it will rely on the ADR
  0003-style mocked dispatch test plus a manual smoke test deferred to
  whenever real AnVIL credentials are available.

## Success conditions

- Starting from the seed catalog, a user can reach every leaf in the
  nested bundle fixture (`b8cd0667-2c33-4c9f-967b-161b905932c9`, 3
  levels deep) and add any of them to the cart, without the app
  assuming a fixed drill-down depth.
- A leaf's metadata (name, size, checksum) is visible before "Add to
  cart" is enabled for it — the probe-before-commit requirement.
- The cart never contains a bundle id.
- Switching the backend selector from `starterkit` to `anvil` changes
  no code path other than which `drs_resolve()` arguments `mod_checkout`
  supplies.
- Checkout against the starter-kit container produces links/manifest
  entries that are independently fetchable (e.g. via `curl`/`wget`),
  matching the behavior already demonstrated manually before this
  project started.
