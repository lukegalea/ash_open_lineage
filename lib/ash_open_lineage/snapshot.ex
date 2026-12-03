defmodule AshOpenLineage.Snapshot do
  @moduledoc """
  Snapshot value contract for planning proposals (PLN-3).

  A snapshot is the immutable, digest-carrying envelope a planning kernel
  proposes against: who is asking, as of when, over which knowledge horizon,
  with which resolved inputs and which pinned model definitions. It carries
  references and hashes only — never resource payloads.

  Shared vocabulary (owner decision 2026-11-05, reconciliation round 0.2.1):
  `purpose` is a dotted atom (e.g. `:"extraction.quote_v1"`,
  `:"planning.personal_week"`, extensible by deliberate first-party edit);
  `world` is `:operational | :scenario`; input `status` is
  `:value | :unresolved | :invalid | :missing_citation`.

  Pure data: no Ash dependency. Digest computation lives in
  `AshOpenLineage.Snapshot.CanonicalJSON` (RFC 8785 canonical JSON).
  """

  defmodule Input do
    @moduledoc "One snapshot input: a reference to a read resource row and its content hash."

    @enforce_keys [:key, :role, :status]
    defstruct [:key, :role, :status, :source, :content_hash]

    @type source :: %{
            required(:resource) => module() | String.t(),
            required(:id) => String.t(),
            required(:version_number) => integer()
          }

    @type status :: :value | :unresolved | :invalid | :missing_citation | atom()

    @type t :: %__MODULE__{
            key: String.t(),
            role: atom(),
            status: status(),
            source: source() | nil,
            content_hash: String.t() | nil
          }
  end

  defmodule Definition do
    @moduledoc "One pinned definition (model, checker, validator) in the snapshot."

    @enforce_keys [:kind, :key, :version, :content_hash]
    defstruct [:kind, :key, :version, :content_hash]

    @type kind :: :dmn | :bpmn | :mzn | :validator | :mapping | atom()

    @type t :: %__MODULE__{
            kind: kind(),
            key: String.t(),
            version: String.t(),
            content_hash: String.t()
          }
  end

  @enforce_keys [:id, :purpose, :effective_at, :knowledge_cutoff, :world, :authority]
  defstruct [
    :id,
    :purpose,
    :effective_at,
    :knowledge_cutoff,
    :world,
    :authority,
    :inputs,
    :definitions,
    :payload_hash,
    :digest
  ]

  @type authority :: %{
          required(:tenant) => String.t() | nil,
          required(:actor_id) => String.t() | nil,
          required(:completeness) => atom()
        }

  @type t :: %__MODULE__{
          id: String.t(),
          purpose: atom(),
          effective_at: DateTime.t(),
          knowledge_cutoff: DateTime.t(),
          world: :operational | :scenario | atom(),
          authority: authority(),
          inputs: [Input.t()],
          definitions: [Definition.t()],
          payload_hash: String.t() | nil,
          digest: String.t() | nil
        }

  @typedoc """
  One pinned item that no longer matches. `kind` says whether it was an input or
  a definition, `key` names it (`{definition_kind, key}` for a definition),
  `reason` is `:changed` or `:missing`, and `pinned` and `current` are the
  compared fingerprints (`nil` when missing).
  """
  @type drift :: %{
          kind: :input | :definition,
          key: String.t() | {atom(), String.t()},
          reason: :changed | :missing,
          pinned: map(),
          current: map() | nil
        }

  @doc """
  Compares a pinned snapshot with the same snapshot built from current state and
  reports every pinned input and definition that no longer matches. An empty
  list means the pin still holds.

  Pure: it reads the two structs and nothing else. Inputs are compared by
  `status`, source version number and `content_hash`; definitions, found by
  `{kind, key}`, by `version` and `content_hash`. Anything pinned and absent from
  `current` is `:missing`. Items only `current` has are not drift: the pin never
  covered them. The report is ordered as the pinned snapshot lists them.
  """
  @spec recheck(t(), t()) :: [drift()]
  def recheck(%__MODULE__{} = pinned, %__MODULE__{} = current) do
    current_inputs = Map.new(List.wrap(current.inputs), &{&1.key, &1})
    current_defs = Map.new(List.wrap(current.definitions), &{{&1.kind, &1.key}, &1})

    input_drift =
      for input <- List.wrap(pinned.inputs),
          drift =
            drift(:input, input.key, input_print(input), input_print(current_inputs[input.key])),
          do: drift

    definition_drift =
      for definition <- List.wrap(pinned.definitions),
          key = {definition.kind, definition.key},
          drift =
            drift(
              :definition,
              key,
              definition_print(definition),
              definition_print(current_defs[key])
            ),
          do: drift

    input_drift ++ definition_drift
  end

  defp drift(_kind, _key, print, print), do: nil

  defp drift(kind, key, pinned, nil),
    do: %{kind: kind, key: key, reason: :missing, pinned: pinned, current: nil}

  defp drift(kind, key, pinned, current),
    do: %{kind: kind, key: key, reason: :changed, pinned: pinned, current: current}

  defp input_print(nil), do: nil

  defp input_print(%Input{} = input) do
    %{
      status: input.status,
      version_number: input.source && input.source.version_number,
      content_hash: input.content_hash
    }
  end

  defp definition_print(nil), do: nil

  defp definition_print(%Definition{} = definition),
    do: %{version: definition.version, content_hash: definition.content_hash}

  @doc """
  Returns the snapshot with `digest` computed over the canonical encoding of
  every other field (RFC 8785, SHA-256 hex, lowercase).
  """
  @spec put_digest(t()) :: t()
  def put_digest(%__MODULE__{} = snapshot) do
    %{snapshot | digest: AshOpenLineage.Snapshot.CanonicalJSON.digest(snapshot)}
  end
end
