<!-- SPDX-FileCopyrightText: 2026 Luke Galea -->
<!-- SPDX-License-Identifier: MIT -->

# Events, transports and testing

Reference for [AshOpenLineage](../README.md).

## The leak rule

**The notifier's facets carry structural names only** — job,
resource, action and table names. Never actor identities, never tenant ids,
never filter or argument values. Lineage answers *what moved*; who moved it and
for whom lives in the host's audit trail. The test suite enforces this by
injecting an actor and a tenant into a run and asserting neither string appears
anywhere in the event — and it proves the assertion bites by failing it against
a deliberately-leaking map first.

`fail/3` is the one place a caller's text enters an event: the reason you pass becomes the `error`
facet's `errorMessage`. Do not pass data or identities in it.

**Snapshot envelope scope:** the `AshOpenLineage.Snapshot` struct and the
`ashOpenLineageSnapshot` run facet carry references and hashes only — digests,
purposes, counts and definition kinds. The snapshot envelope never contains
actor identities, tenant ids, or data values, and the facet reduces it further
to a single digest fingerprint.

## Shape of an event

```json
{
  "eventTime": "2026-01-01T00:00:00Z",
  "eventType": "COMPLETE",
  "producer": "https://github.com/lukegalea/ash_open_lineage",
  "schemaURL": "https://openlineage.io/spec/2-0-2/OpenLineage.json#/$defs/RunEvent",
  "inputs": [],
  "outputs": [{"namespace": "catalog", "name": "tickets"}],
  "job": {"namespace": "support", "name": "ticket.create"},
  "run": {
    "runId": "9b2f4c1e-7d3a-4e58-b6c0-2a1f8e5d4c37",
    "facets": {
      "parent": {"_producer": "...", "_schemaURL": "...", "run": {"runId": "..."}},
      "ashOpenLineageProducer": {
        "_producer": "...", "_schemaURL": "...",
        "producer_name": "support.ticket.create",
        "correlationId": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
        "depth": 1
      }
    }
  }
}
```

* Job name is `"{resource_singular}.{action_name}"`; the namespace defaults to
  the domain module's last segment, underscored — override with `namespace` in
  the `lineage` section when your catalogue needs to match other producers.
* The dataset comes from the resource's `postgres do table end` declaration
  (schema-qualified when a schema is set). A resource with no postgres table
  contributes **no dataset** rather than a guess.
* `runId` is derived from the host's correlation id and the job —
  `sha256("{correlation}/{namespace}/{job}")` formatted UUID-shaped — so each
  job gets its own run within one correlation, and repeat invocations of the
  same job in that correlation share it. The correlation id itself travels in
  the `ashOpenLineageProducer` facet as `correlationId` (with `depth`). That
  field joins a lineage event to the host's audit trail (and to its logs, if
  the host logs the same id) only when the configured provider returns a
  stable id for the whole operation, as a per-request provider does. The
  default provider mints a fresh UUID on every call, so its `correlationId`
  matches nothing else, not even the id the `runId` was derived from. The
  `parent` facet appears only when depth is above zero *and*
  `:parent_id_provider` returns an id (the example above shows depth 1 with a
  provider configured); otherwise it is omitted.
* START/FAIL for resource actions are deliberately out of scope ([ADR 0012](https://github.com/lukegalea/ash_enterprise/blob/main/docs/adr/0012-openlineage-and-marquez.md)): a
  notifier can only state what already happened. The host emits its own START
  via `AshOpenLineage.emit/2` before a call when it wants one.

## Transports

* `AshOpenLineage.Transport.Req` — `POST {http_base_url}/api/v1/lineage`.
  Errors return as `{:error, term}`, never raise.
* `AshOpenLineage.Transport.InMemory` — Agent-backed store with `events/0`,
  for tests and dev (`start_supervised!(AshOpenLineage.Transport.InMemory)`).
  `entries/0` returns `{event, meta}` pairs, for tests that check host
  metadata.

Anything implementing `send(event :: map()) :: :ok | {:error, term()}` works
with the `transport` DSL option.

### Host metadata (`send/2`)

A transport may also implement the optional callback
`send(event, meta) :: :ok | {:error, term()}`. When it does, the library calls
it instead of `send/1` (`AshOpenLineage.Transport.dispatch/3` makes the
choice), and `meta` carries host context the event never does:

* from the notifier: `%{tenant: tenant, resource: resource, action: action_name}`,
  where `tenant` is the action's changeset tenant, or `nil`;
* from `emit/2` and `fail/3`: whatever map you pass as the `:meta` option
  (default `%{}`).

This is for a host transport that stores events in its own database and needs
to scope the rows, typically by tenant:

```elixir
defmodule MyApp.Lineage.StoreTransport do
  @behaviour AshOpenLineage.Transport

  @impl true
  # qualified: an unqualified send/2 would clash with Kernel.send/2
  def send(event), do: __MODULE__.send(event, %{})

  @impl true
  def send(event, meta) do
    MyApp.Lineage.store_event(event, tenant: meta[:tenant])
  end
end

AshOpenLineage.emit(job, run_id: run_id, meta: %{tenant: tenant})
```

`meta` stays in-process. The library never serialises it and never copies any
of it into the event, and `AshOpenLineage.Transport.Req` ignores it. The leak
rule is about the event and still holds; the leak test checks that a tenant
reaches `meta` while the event built for the same action stays clean.

### Run ids for your own jobs

`AshOpenLineage.run_id(correlation_id, namespace, job_name)` is the
derivation the notifier uses for resource jobs. A host emitting its own jobs
inside one correlation can pass it as `:run_id`, so each job gets its own
stable run just as resource jobs do:

```elixir
run_id = AshOpenLineage.run_id(correlation_id, "ingestion", "gmail.sync")
AshOpenLineage.emit(job, event_type: :start, run_id: run_id)
```

## Testing your own integration

```elixir
setup do
  start_supervised!(AshOpenLineage.Transport.InMemory)
  :ok
end

test "creating a ticket is traceable" do
  Ash.create!(Ash.Changeset.for_create(Ticket, :create, %{...}))
  assert [%{"eventType" => "COMPLETE", "job" => %{"name" => "ticket.create"}}] =
           AshOpenLineage.Transport.InMemory.events()
end
```

## Spec fixture provenance

`priv/openlineage/s/run-event.json` is the OpenLineage **2-0-2** schema,
vendored **verbatim** from `https://openlineage.io/spec/2-0-2/OpenLineage.json`
— the consolidated model whose `$defs/RunEvent` defines the RunEvent. (The
historical `.../spec/2-0-2/OpenLineageRunEvent.json` URL now 404s; the
consolidated file is where that content lives, and it is self-contained — all
`$ref`s are local.) The conformance suite validates built events against it with
`ex_json_schema`. `priv/openlineage/facets/ash_open_lineage_producer_facet.json`
is this library's own facet schema, shipped so the facet's `_schemaURL` points
at something real.

## Snapshots

`AshOpenLineage.Snapshot` is a value that pins what a proposal or a document was made from: inputs
by reference and content hash, and definitions by kind, key, version and hash.

- `Snapshot.put_digest/1` sets the digest over the canonical JSON (RFC 8785, SHA-256) of the other fields.
- `Snapshot.recheck/2` compares a pinned snapshot with one built from current state and lists what
  changed or went missing.
- `AshOpenLineage.Event.snapshot_facet/2` returns the `ashOpenLineageSnapshot` run facet: digest,
  purpose, input count and definition kinds. Nothing adds it to an event for you.

The facet accepts only known values. Definition kinds are `:dmn`, `:bpmn`, `:mzn`, `:validator` and
`:mapping`. Purposes are `:"extraction.quote_v1"` and `:"planning.personal_week"` plus any you list:

```elixir
config :ash_open_lineage, extra_snapshot_purposes: [:"billing.invoice_run"]
```

Anything else raises `ArgumentError`.
