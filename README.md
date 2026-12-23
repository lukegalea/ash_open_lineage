# AshOpenLineage

<!-- SPDX-FileCopyrightText: 2026 Luke Galea -->
<!-- SPDX-License-Identifier: MIT -->

<!-- package-card:overview:start -->

Send OpenLineage 2-0-2 run events from Ash create, update and destroy actions and from other jobs. Events from resource actions name jobs, resources and tables, never actors, tenants or data values.

- **Status:** early. 0.x and git only.
- **On the [spectrum](https://github.com/lukegalea/ash_enterprise/blob/main/docs/manifesto/08-models-observe-declarations-decide.md#the-spectrum):** underneath it: every rung uses this. It records which data moved where. It decides nothing.
- **Where it fits:** [the domain map](https://github.com/lukegalea/ash_enterprise/blob/main/docs/DOMAIN-MAP.md).

<!-- package-card:overview:end -->

## The idea in thirty seconds

Attach the extension to a resource:

```elixir
defmodule MyApp.Support.Ticket do
  use Ash.Resource,
    domain: MyApp.Support,
    data_layer: AshPostgres.DataLayer,
    extensions: [AshOpenLineage.Extension]

  postgres do
    repo MyApp.Repo
    table "tickets"
  end

  lineage do
    transport AshOpenLineage.Transport.Req
  end

  # ...
end
```

Configure what the host supplies:

```elixir
config :ash_open_lineage,
  # run ids are derived from this (see AshOpenLineage.CorrelationProvider)
  correlation_provider: MyApp.Correlation,
  # optional: module exporting parent_id/0, for the parent run facet
  parent_id_provider: MyApp.ParentRunId,
  # for AshOpenLineage.Transport.Req
  http_base_url: "http://localhost:5000"
```

Each successful create, update and destroy now sends one `COMPLETE` RunEvent to any endpoint that
speaks the OpenLineage HTTP API.

Data that moves outside a resource action still needs a node, so emit it yourself:

```elixir
job = %{
  namespace: "ingestion",
  name: "gmail.sync",
  inputs: ["gmail"],
  outputs: [%{namespace: "warehouse", name: "raw.gmail_messages"}]
}

AshOpenLineage.emit(job, event_type: :start, run_id: run_id)
# ... run the job ...
AshOpenLineage.emit(job, event_type: :complete, run_id: run_id)
# or, when it goes wrong:
AshOpenLineage.fail(job, "job crashed", run_id: run_id)
```

## Installation

```elixir
def deps do
  [
    {:ash_open_lineage, github: "lukegalea/ash_open_lineage"}
  ]
end
```

- Elixir 1.20 or later, and Ash 3.39 or later.
- It brings `scoped_env`, a git dependency pinned to tag `v0.1.0`. If another dependency asks for a
  different tag, declare it yourself with `override: true`.
- Datasets come from `ash_postgres` table declarations. Without `ash_postgres`, events carry no dataset.
- The package needs no database of its own.

## Works with

<!-- package-card:works-with:start -->

| With | You get | How it arrives | Where they join |
|---|---|---|---|
| `ash_postgres` | Datasets named from each resource's table. | optional dependency | [code](lib/ash_open_lineage/info.ex) |
| `ash_platform` | A `lineage:` option on the base resource names the transport for all its resources, when the base also lists the extension. | joined by the host, or by the other package | [code](lib/ash_open_lineage/extension.ex) |
| `ash_discrete_business_events` | Start, complete and fail events around ingestion and mapping runs. | joined by the host, or by the other package | [code](lib/ash_open_lineage.ex) |
| `ash_planning` | Pinned snapshots that can be rechecked before a proposal is applied. | joined by the host, or by the other package | [code](lib/ash_open_lineage/snapshot.ex) |
| `ash_paper` | A content-hashed record of what produced a document. | joined by the host, or by the other package | [code](lib/ash_open_lineage/snapshot/canonical_json.ex) |

<!-- package-card:works-with:end -->

## What it adds

<!-- package-card:surfaces:start -->

| Surface | Kind |
|---|---|
| [`lineage do … end`](lib/ash_open_lineage/dsl.ex) | DSL on a resource: transport, namespace, producer, emit_on |
| [`AshOpenLineage.emit/2`, `fail/3`, `run_id/3`](lib/ash_open_lineage.ex) | API for jobs outside resource actions |
| [`AshOpenLineage.Transport`](lib/ash_open_lineage/transport.ex) | behaviour, with HTTP and in-memory transports |
| [`AshOpenLineage.CorrelationProvider`](lib/ash_open_lineage/correlation_provider.ex) | behaviour the host implements for run ids |
| [`AshOpenLineage.Snapshot`](lib/ash_open_lineage/snapshot.ex) | value type: pinned inputs and definitions |

<!-- package-card:surfaces:end -->

## See it working

<!-- package-card:journeys:start -->

A worked example that CI runs: [`test/ash_open_lineage/notifier_test.exs`](test/ash_open_lineage/notifier_test.exs).

<!-- package-card:journeys:end -->

## What it does not do

<!-- package-card:limits:start -->

- Resource actions emit `COMPLETE` only. Reads emit nothing, and you send `START` and `FAIL` yourself.
- Without your own correlation provider, run ids are fresh UUIDs that join to nothing.
- The reason passed to `fail/3` is copied into the event, so keep data and identities out of it.
- When a resource action's event cannot be sent, the failure is logged. The event is not retried or stored.
- It does not run a lineage catalogue. You supply the endpoint.

<!-- package-card:limits:end -->

## Guides

- [Events, transports and testing](docs/events.md): the event shape, the leak rule, host transports,
  run ids, snapshots and test setup.
- [`usage-rules.md`](usage-rules.md): rules for integrating the package.
- [ADR 0012](https://github.com/lukegalea/ash_enterprise/blob/main/docs/adr/0012-openlineage-and-marquez.md):
  the decision this package follows.

## Licence

[MIT](LICENSE). Every source file carries an SPDX header.
