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

### Batching

Multiple metrics can be packed into a single UDP datagram by joining serialized
packets with `'\n'`:

```
metric1:1|c\nmetric2:3.14|g|#env:prod
```

Constraints:
- No individual packet may contain `'\n'` (receivers split on `'\n'`).
- Total batch size must not exceed `MAX_PACKET_SIZE` (65507 bytes — IPv4 UDP
  max payload after IP+UDP headers).
- Each packet must be non-empty.

## Project layout

```
src/
  Metric.dfy    — metric types, name / value / sample-rate predicates
  Tags.dfy      — tag validation, join, serialize
  Packet.dfy    — packet builder + structural lemmas
  Batch.dfy     — multi-metric batching (BuildBatch, BatchContainsAllPackets)
  Client.dfy    — public API (CounterPacket, GaugePacket, …)
test/
  PacketTests.dfy — proven properties of the packet format
  BatchTests.dfy  — proven properties of batch construction
dfyconfig.toml
```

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
   - `BatchContainsAllPackets` — every input packet appears verbatim in the batch
     output at the byte offset given by `BatchOffset(packets, i)`.
   - `EmptyBatch` / `SingleElementBatch` — edge-case identities for 0- and 1-packet
     inputs.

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

To add a new metric type (e.g. `Distribution` already exists; add `Event`):

1. Add a variant to `MetricType` in `Metric.dfy`.
2. Add its suffix to `TypeSuffix`.
3. Add a builder function in `Client.dfy` following the `CounterEnvelope` pattern.
4. Add a test lemma in `test/PacketTests.dfy`.
