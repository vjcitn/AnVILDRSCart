# ADR 0002: Bundle detection and recursive drill-down

## Status

Accepted (implemented in `R/drs_client.R`, M1).

## Context

Not every DRS id resolves to a downloadable blob. Some ids are
**bundles**: the object metadata has a `contents` element (an array of
child `{name, id, drs_uri}` entries) instead of `access_methods`. Calling
`drs_resolve_access()` on a bundle must fail, not silently return nothing.

Testing against the starter-kit fixture data showed this is not a single
flat level: the dataset-level bundle
(`b8cd0667-2c33-4c9f-967b-161b905932c9`) contains family-level entries
that are themselves bundles, which in turn contain individual-level leaf
objects (the actual phenopacket blobs). Any UI built on top must assume
arbitrary nesting depth, not a fixed one-hop "bundle of leaves" model.

A product requirement sharpened this further: before a bundle's child is
added to the cart, the user should be able to *probe its metadata*
(size, checksum, mime type, and whether it is itself a bundle) rather
than committing to a download blind.

## Decision

- `drs_is_bundle(object)`: `TRUE` iff `object$contents` is present and
  non-empty. Checked on already-fetched metadata — no extra HTTP call.
- `drs_bundle_contents(object)`: returns a tibble of immediate children
  (`name`, `id`, `drs_uri`) for a bundle; errors if called on a
  non-bundle.
- `drs_resolve_access()` checks `drs_is_bundle()` before failing, and
  gives a specific error naming the object as a bundle and pointing at
  `drs_bundle_contents()`, rather than a generic "no access_methods"
  message.
- No automatic recursive flattening is provided by the client layer.
  Recursion is the caller's responsibility: fetch a child's metadata via
  `drs_get_object()`, check `drs_is_bundle()` again, and repeat. This
  keeps the client layer simple and lets the UI (ADR 0004) control how
  much of a bundle tree to materialize at once, rather than eagerly
  walking an arbitrarily deep/wide tree on every catalog load.

## Consequences

- The cart only ever holds leaf object ids (objects with
  `access_methods`); bundle ids are never added directly.
- The Shiny layer must implement a drill-down control (a `selectInput`
  or similar, re-populated at each level) rather than assuming one
  dropdown suffices — see ADR 0004.
- Metadata probing (`drs_get_object()` on a candidate child) is already
  a side-effect-free, cheap call, so "probe before deciding to add to
  cart" requires no new client-layer capability — it is exactly
  `drs_get_object()` used on demand.

## Success conditions

- `drs_is_bundle()` correctly classifies both the dataset-level and
  family-level fixture bundles, and the individual-level leaf objects.
- A UI drill-down can reach every leaf in the
  `b8cd0667-2c33-4c9f-967b-161b905932c9` fixture tree (3 levels) using
  only `drs_is_bundle()` + `drs_bundle_contents()` + `drs_get_object()`,
  with no hardcoded depth limit.
- Attempting to resolve a bundle id directly produces an error that
  names it as a bundle, not a generic failure.
