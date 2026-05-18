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
  Client.dfy    — public API (CounterPacket, GaugePacket, DistributionPacket, …)
test/
  PacketTests.dfy — proven properties of the packet format
dfyconfig.toml
```

## Public API

`Client.dfy` exposes three metric builders, each with machine-checked contracts:

| Builder | Value type | Wire suffix | Ensures |
|---|---|---|---|
| `CounterEnvelope` / `CounterPacket` | `int` | `c` | `ValidEnvelope` / `\|result\| > 0` |
| `GaugeEnvelope` / `GaugePacket` | `real` | `g` | `ValidEnvelope` / `\|result\| > 0` |
| `DistributionEnvelope` / `DistributionPacket` | `real` | `d` | `ValidEnvelope` / `\|result\| > 0` |

All builders share the same signature shape:

```dafny
function <Type>Envelope(name: string, value: <T>,
                        tags: seq<string>, cfg: Config): Envelope
  requires ValidMetricName(name)
  requires Tags.ValidTags(tags)
  requires ValidConfig(cfg)
  ensures ValidEnvelope(<Type>Envelope(...))

function <Type>Packet(name: string, value: <T>,
                      tags: seq<string>, cfg: Config): string
  requires ValidMetricName(name)
  requires Tags.ValidTags(tags)
  requires ValidConfig(cfg)
  ensures |<Type>Packet(...)| > 0
```

`DistributionEnvelope` / `DistributionPacket` use the DogStatsD `d` suffix per
[the DogStatsD spec](https://docs.datadoghq.com/developers/dogstatsd/datagram_shell/).
Distribution metrics are aggregated server-side across all hosts, unlike Histogram
which aggregates per host.

## Verification approach

Correctness is enforced at three levels:

1. **Predicates** (`ValidMetricName`, `ValidTag`, `ValidSampleRate`, …) — define
   what "valid input" means.
2. **Function contracts** (`requires` / `ensures`) — callers are statically
   prevented from constructing invalid envelopes; callees guarantee packet shape.
3. **Lemmas** — named theorems proven by Dafny's SMT backend, e.g.
   - `PacketColonAfterName` — the `:` separator is always at position `|name|`.
   - `PacketPipeAfterValue` — `|` type-delimiter is always present.
   - `FullSampleRateNoAtSign` — `@` section absent when `sampleRate == 1.0`.
   - `SerializeTagsNonEmptyStartsWithPipeHash` — tag section always starts `|#`.
   - `DistributionPacketHasCorrectSuffix` — Distribution packet ends with `|d`.
   - `DistributionPacketContainsColon` — `:` separator always present.

Two functions are marked `{:extern}` (`RealToString`, `IntToString`): their
implementations live outside Dafny, but their contracts (non-empty result) are
assumed and enforced at every call site.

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

To add a new metric type (e.g. `Event`):

1. Add a variant to `MetricType` in `Metric.dfy`.
2. Add its suffix to `TypeSuffix`.
3. Add `<Type>Envelope` and `<Type>Packet` in `Client.dfy` following the
   `DistributionEnvelope` / `DistributionPacket` pattern.
4. Add at least two test lemmas in `test/PacketTests.dfy`: one proving the
   correct type-suffix character(s) and one proving `:` is present.
