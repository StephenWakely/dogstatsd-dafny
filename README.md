# dogstatsd-dafny

A formally verified DogStatsD client written in [Dafny](https://dafny.org/).

The goal is not just a working client — it is a *proven-correct* one. Every step
from metric name validation through wire-format serialization carries machine-checked
contracts (preconditions, postconditions, lemmas).

## Protocol

DogStatsD wire format:

```
<name>:<value>|<type>[|@<sampleRate>][|#<tag1>,<tag2>,...]
```

| Field         | Example           | Notes                              |
|---------------|-------------------|------------------------------------|
| `name`        | `http.requests`   | `[a-zA-Z0-9._-]+`                 |
| `value`       | `42` / `3.14`     | Non-empty string                   |
| `type`        | `c` `g` `ms` `h` `s` `d` | Counter/Gauge/Timer/Histogram/Set/Distribution |
| `sampleRate`  | `@0.1`            | Omitted when 1.0                   |
| `tags`        | `#env:prod,host:web01` | Omitted when empty            |

## Project layout

```
src/
  Metric.dfy    — metric types, name / value / sample-rate predicates
  Tags.dfy      — tag validation, join, serialize
  Packet.dfy    — packet builder + structural lemmas
  Client.dfy    — public API (CounterPacket, GaugePacket, …)
test/
  PacketTests.dfy — proven properties of the packet format
dfyconfig.toml
```

## Namespace convention

`Config.namespace` must be either empty (`""`) or a dot-terminated string whose
characters are all valid metric-name characters (e.g. `"myapp."`, `"infra.k8s."`).

This invariant is enforced in two places:

- `ValidConfig` requires `|ns| == 0 || (ValidMetricName(ns) && ns[|ns|-1] == '.')`.
- `ApplyNamespace` carries the same `requires` clause, so Dafny statically
  rejects any call site that might pass a non-terminated namespace.

The postcondition `ensures ValidMetricName(ApplyNamespace(ns, name))` is proven
via the `ValidMetricNameConcat` lemma in `Metric.dfy`, which shows that
concatenating two strings with only valid name characters produces a string with
only valid name characters.

**Rationale:** requiring a trailing `'.'` is the simplest invariant that makes
`ns + name` trivially valid — no scanning of the concatenated string is needed,
and the contract is self-documenting at the call site.

## Verification approach

Correctness is enforced at three levels:

1. **Predicates** (`ValidMetricName`, `ValidTag`, `ValidSampleRate`, …) — define
   what "valid input" means.
2. **Function contracts** (`requires` / `ensures`) — callers are statically
   prevented from constructing invalid envelopes; callees guarantee packet shape.
3. **Lemmas** — named theorems proven by Dafny's SMT backend, e.g.
   - `PacketPrefixIsName` — `BuildPacket(e)[..|e.name|] == e.name` (first `|name|` bytes are always the metric name).
   - `PacketColonAfterName` — the `:` separator is always at position `|name|`.
   - `PacketPipeAfterValue` — `|` type-delimiter is always at index `|name| + 1 + |value|`.
   - `PacketTypeAfterPipe` — the type-suffix slice matches `TypeSuffix(metricType)`.
   - `FullSampleRateNoAtSign` — `@` section absent when `sampleRate == 1.0`.
   - `SerializeTagsNonEmptyStartsWithPipeHash` — tag section always starts `|#`.

### PacketPipeAfterValue verification note

`PacketPipeAfterValue` asserts two properties:

```dafny
ensures |BuildPacket(e)| > |e.name| + 1 + |e.value|
ensures BuildPacket(e)[|e.name| + 1 + |e.value|] == '|'
```

`BuildPacket` expands to:

```
e.name + ":" + e.value + "|" + TypeSuffix(...) + SampleRateSection(...) + SerializeTags(...)
```

The literal `"|"` at position `|e.name| + 1 + |e.value|` is structurally fixed by the
concatenation; Dafny's SMT backend discharges both goals automatically — no `calc` hints
required. The lemma body is empty (`{}`).

`PacketTypeAfterPipe` also discharges automatically: Dafny's SMT backend proves
the slice identity directly from `BuildPacket`'s string-concatenation structure,
with no `calc` hints required.

### Extern functions

Two functions are marked `{:extern} {:axiom}` (`RealToString`, `IntToString`): their
implementations live outside Dafny. The `{:axiom}` attribute tells Dafny to accept the
`ensures` clauses (non-empty result) as axioms rather than goals, suppressing warnings
about unverified postconditions on imported functions. The contract is still enforced
at every call site.

## Prerequisites

- [Dafny 4.x](https://github.com/dafny-lang/dafny/releases)
- Z3 (bundled with the Dafny release)

## Running the verifier

```bash
dafny verify dfyconfig.toml
```

To verify a single file:

```bash
dafny verify src/Packet.dfy
```

## Building / compiling

Dafny can compile to several target languages. The extern functions
(`RealToString`, `IntToString`) must be provided by the target-language shim.

```bash
# Example: compile to C#
dafny build --target:cs src/Client.dfy
```

## Extending

To add a new metric type (e.g. `Distribution` already exists; add `Event`):

1. Add a variant to `MetricType` in `Metric.dfy`.
2. Add its suffix to `TypeSuffix`.
3. Add a builder function in `Client.dfy` following the `CounterEnvelope` pattern.
4. Add a test lemma in `test/PacketTests.dfy`.
