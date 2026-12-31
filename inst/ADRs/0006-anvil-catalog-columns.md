# ADR 0006: AnVIL catalog metadata and column selection

## Status

Accepted (2026-12-31). Implemented and confirmed working in an AnVIL workspace.

Amended (2026-12-31): example files are no longer shown in place of a
workspace's own. `run_cart_app()` does not start without a current
workspace unless called with `local = TRUE`, and an unusable `anvil_file`
table gives an empty catalog with an explanation. `survey_tables()` was
added to help with the open question below.

## Context

ADR 0004 planned a small seed catalog. In AnVIL the catalog is now the
workspace's own `anvil_file` table (`AnVILGCP::avtable("anvil_file")`),
11493 rows in the 1000 Genomes workspace. Only three of its 18 columns
were kept, and they were displayed as uri, name, size.

- A `drs://` URI is long and opaque. It identifies a file to the
  resolver but does not help a person choose one.
- The discarded columns do help: reference assembly, data modality, file
  format, file path.
- Column sets vary between workspaces, so the useful ones cannot be
  hardcoded.

## Decision

- `.anvil_catalog()` keeps the whole table: core columns `uri`, `name`,
  `size`, then every other column under its original name. List columns
  are flattened to comma-separated text.
- A **Columns** tab, directly after Catalog, holds a checkbox group of
  all available columns (`mod_columns`). Checking one adds it to the
  Catalog table.
- `name`, `size` and `uri` are checked by default. `uri` can be
  unchecked, and is always the rightmost column when shown.
- The `pfb:` prefix is dropped from labels only.
- The table is read once per session, by a reactive in the app server
  shared between `mod_columns` and `mod_catalog`.
- The starterkit catalog keeps its fixed display.

## Consequences

- The table's search box covers displayed columns only, so checking a
  column also makes its text searchable.
- Changing the columns redraws the table, which clears its row
  selection, search text and page. Cart contents are unaffected.
- Workspace tables edited during a session are not seen until the app is
  restarted.

## Open: building a cart from other tables

Donor, biosample, activity and sequencing metadata live in other
workspace tables. A flexible cart builder would filter on those and
arrive at a set of files. Still to be settled:

- which tables, other than `anvil_file`, can be relied on to hold DRS
  references. This has to be inferred from each workspace's own tables,
  so workspaces need surveying first;
- which columns link each table to `anvil_file`, and whether those links
  are consistent across AnVIL workspaces;
- how one-to-many links (one donor, many files) are displayed;
- whether the user picks tables and keys, or the app infers them;
- adding many rows to the cart at once, which the single-row selection
  does not allow.

First survey (2026-12-31, a Human Pangenome Reference Consortium
workspace): `survey_tables()` ran to completion and found DRS references
outside `anvil_file`. For example, `assembly_annotation` has 47 rows,
and its `pfb:pat_repeat_masker`, `pfb:pat_hg38_cat_genes` and
`pfb:pat_asat` columns hold references in 47, 44 and 47 of them. It also
raised two points:

- The survey is slow, probably unavoidably, since it reads every table
  in full. Its result may be worth caching, and how the app should use
  it is undecided.
- References in other tables may all be redundant with `anvil_file`.
  This has not been checked; comparing the sets of URIs would settle it.
  If so, other tables matter for choosing files, not for finding them.

This needs its own ADR. Keeping the full `anvil_file` table, including
its id columns, is the groundwork for it.

## Success conditions

- Every `anvil_file` column is offered, with none named in the code
  beyond the three core ones.
- Checking a column shows it in the Catalog table without a new query to
  the workspace.
- `uri` is never displayed to the left of another column.
