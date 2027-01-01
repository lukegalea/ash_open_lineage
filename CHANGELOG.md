<!-- SPDX-FileCopyrightText: 2026 Luke Galea -->
<!-- SPDX-License-Identifier: MIT -->

# Changelog

## Unreleased

- Lock ash 3.43.2 and mint 1.12.2 for this repository's own builds, past their published advisories. The
  requirements in `mix.exs` are unchanged: a host takes the fixes in its own lock.
- Configuration is read through `ScopedEnv.get_env/3` ([scoped_env](https://github.com/lukegalea/scoped_env)), which is `Application.get_env/3` outside a test build. A host whose test build sets `config :scoped_env, process_overrides?: true` can change `:transport`, `:http_base_url`, `:correlation_provider`, `:parent_id_provider` or `:extra_snapshot_purposes` for one test with `ScopedEnv.Test.put_env(:ash_open_lineage, key, value)`, so that test can run async.
- Clear the `mix hex.audit` advisories: ash 3.39.1 (EEF-CVE-2026-126333, EEF-CVE-2026-135701, EEF-CVE-2026-137159, EEF-CVE-2026-140867), ash_sql 0.9.1 (EEF-CVE-2026-128360) and yaml_elixir 2.13.0 (EEF-CVE-2026-140436).

## 0.2.2 — Host-extensible snapshot purposes

- **Changed** `AshOpenLineage.Event.snapshot_facet/2` purpose allow-listing to
  read at call time: the built-in defaults
  (`:"extraction.quote_v1"`, `:"planning.personal_week"`) plus the host's
  `config :ash_open_lineage, :extra_snapshot_purposes, [...]` — still a
  deliberate host act (a reviewed config commit), never a call-site option,
  and a host can now extend without patching the module. Anything in neither
  list still raises `ArgumentError`; definition kinds remain first-party-edit
  only. Previously the list was frozen at compile time, so a host's own
  snapshot purpose (e.g. a planning model's) could not emit the facet without
  a first-party edit to this library.

## Unreleased

- Configuration is read through `ScopedEnv.get_env/3` ([scoped_env](https://github.com/lukegalea/scoped_env)), which is `Application.get_env/3` outside a test build. A host whose test build sets `config :scoped_env, process_overrides?: true` can change `:transport`, `:http_base_url`, `:correlation_provider`, `:parent_id_provider` or `:extra_snapshot_purposes` for one test with `ScopedEnv.Test.put_env(:ash_open_lineage, key, value)`, so that test can run async.
- **Added** `AshOpenLineage.Snapshot.recheck/2`: a pure comparison of a pinned
  snapshot with the same snapshot built from current state, listing each pinned
  input or definition that changed or went missing.
- **Added** the `:mapping` definition kind to the closed kind list and to the
  `ashOpenLineageSnapshot` facet schema (`definition_kinds` is now an enum).

Requires Elixir 1.20 or later.

## 0.2.1 — Vocabulary reconciliation

Reconciled the shared snapshot vocabulary to the #147 extraction terms
(owner decision 2026-11-05): dotted purposes, `world` becomes
`:operational | :scenario`, input `status` becomes
`:value | :unresolved | :invalid | :missing_citation`. Definition kinds are
unchanged. The cross-host golden digest changed accordingly (envelope
content changed); the old constant is retired.

## 0.2.0 — Snapshot value contract

- **Added** `AshOpenLineage.Snapshot` — a pure value struct (plus nested
  `Snapshot.Input` / `Snapshot.Definition` structs) describing the knowledge
  a solve or check job consumed: purpose, effective/knowledge cutoffs, world,
  authority, input and definition references with content hashes, payload
  hash, and a lowercase hex SHA-256 `digest` over the canonical JSON encoding
  (`AshOpenLineage.Snapshot.CanonicalJSON.encode/1`, RFC 8785; `put_digest/1`
  computes it). No Ash dependency; the envelope carries references and hashes
  only — never actor, tenant, or data values.
- **Added** the `ashOpenLineageSnapshot` run facet
  (`AshOpenLineage.Event.snapshot_facet/2`): digest, purpose, input count, and
  distinct definition kinds — digest/structural values only. Schema vendored at
  `priv/openlineage/facets/ash_open_lineage_snapshot_facet.json`; covered by
  the leak test like every other facet.
