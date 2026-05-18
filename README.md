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
  Client.dfy    — public API (CounterPacket, GaugePacket, SetPacket, …)
test/
  PacketTests.dfy — proven properties of the packet format
dfyconfig.toml
```

## Verification approach

Correctness is enforced at three levels:

1. **Predicates** (`ValidMetricName`, `ValidTag`, `ValidSampleRate`, `ValidSetValue`, …) — define
   what "valid input" means.
2. **Function contracts** (`requires` / `ensures`) — callers are statically
   prevented from constructing invalid envelopes; callees guarantee packet shape.
3. **Lemmas** — named theorems proven by Dafny's SMT backend, e.g.
   - `PacketColonAfterName` — the `:` separator is always at position `|name|`.
   - `PacketPipeAfterValue` — `|` type-delimiter is always present.
   - `FullSampleRateNoAtSign` — `@` section absent when `sampleRate == 1.0`.
   - `SerializeTagsNonEmptyStartsWithPipeHash` — tag section always starts `|#`.
   - `SetPacketHasCorrectSuffix` — Set packet without tags ends with `"|s"`.
   - `SetPacketContainsColon` — Set packet always contains `':'` after name.
   - `ValidSetValueImpliesValidValue` — `ValidSetValue` is strictly stronger than `ValidValue`.

Two functions are marked `{:extern}` (`RealToString`, `IntToString`): their
implementations live outside Dafny, but their contracts (non-empty result) are
assumed and enforced at every call site.

## Client API

`Client.dfy` exposes three metric families, each with an `Envelope` builder and a `Packet` serializer:

| Function | Value type | Requires | Ensures |
|---|---|---|---|
| `CounterEnvelope` | `int` | `ValidMetricName`, `ValidConfig`, `ValidTags` | `ValidEnvelope(result)` |
| `CounterPacket` | `int` | same | `\|result\| > 0` |
| `GaugeEnvelope` | `real` | same | `ValidEnvelope(result)` |
| `GaugePacket` | `real` | same | `\|result\| > 0` |
| `SetEnvelope` | `string` | same + `ValidSetValue(value)` | `ValidEnvelope(result)` |
| `SetPacket` | `string` | same + `ValidSetValue(value)` | `\|result\| > 0` |

### Set metric value constraint: `ValidSetValue`

Set metric values are raw user-supplied strings (e.g. a user ID or IP address).
Unlike numeric values, they are passed through verbatim — but must not contain
DogStatsD wire-format delimiter characters:

```dafny
predicate ValidSetValue(v: string) {
  |v| > 0 &&
  forall i :: 0 <= i < |v| ==> v[i] != '|' && v[i] != ':'
}
```

`ValidSetValue` is strictly stronger than `ValidValue`: the lemma
`ValidSetValueImpliesValidValue` proves this, allowing `SetEnvelope` to
satisfy `ValidEnvelope` without an `assume`.

### Example usage (Dafny)

```dafny
var cfg := Config(host := "localhost", port := 8125,
                  namespace := "myapp.", defaultTags := [],
                  sampleRate := 1.0);

// Unique users: value is a user ID string — no '|' or ':'
var packet := SetPacket("users.active", "user42", [], cfg);
// packet == "myapp.users.active:user42|s"
```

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

To add a new metric type (e.g. `Timer`, `Histogram`, or `Distribution` already have
`TypeSuffix` entries; adding `Event` would require the full sequence):

1. Add a variant to `MetricType` in `Metric.dfy`.
2. Add its suffix to `TypeSuffix`.
3. If the value type has extra constraints (like Set's `ValidSetValue`), add a
   predicate in `Metric.dfy` and a bridging lemma (e.g. `ValidSetValueImpliesValidValue`).
4. Add `*Envelope` and `*Packet` functions in `Client.dfy` following the existing pattern.
5. Add test lemmas in `test/PacketTests.dfy` (suffix check, colon check).

Run `dafny verify dfyconfig.toml` after each step — contracts fail fast.
