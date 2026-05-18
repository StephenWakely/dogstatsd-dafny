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
   - `BuildPacketFitsInUDP` — packet fits agent-local 8192-byte cap given concrete input bounds.

Two functions are marked `{:extern}` (`RealToString`, `IntToString`): their
implementations live outside Dafny, but their contracts (non-empty result) are
assumed and enforced at every call site.

### Packet size enforcement

`MAX_PACKET_SIZE = 8192` caps serialized packet length. This is the Datadog
agent's default `dogstatsd_buffer_size` — packets exceeding it are silently
dropped, never fragmented. The true UDP limit is 65507 bytes (65535 − 8 UDP
header − 20 IP header); the agent-local 8192 byte cap is the binding constraint.

Two definitions wire up the bound:

| Definition | Kind | Description |
|---|---|---|
| `PacketFitsInUDP(p: string)` | predicate | `\|p\| <= MAX_PACKET_SIZE` |
| `BuildPacketFitsInUDP(e: Envelope)` | lemma | given concrete component-length bounds, proves `PacketFitsInUDP(BuildPacket(e))` |

`BuildPacketFitsInUDP` is a **lemma, not a postcondition on `BuildPacket`**.
`RealToString` and `IntToString` are `{:extern}` with no upper-bound in their
contracts; an unconditional `ensures PacketFitsInUDP(...)` on `BuildPacket`
would require an `assume`, which is disallowed. Callers that know their
concrete input bounds invoke the lemma at the call site instead.

Usage pattern:

```dafny
// Caller knows |name| <= 100 and value fits in ~8000 chars.
lemma ShortCounterPacketFitsInUDP(name: string, value: int)
  requires ValidMetricName(name)
  requires |name| <= 100
  ensures PacketFitsInUDP(CounterPacket(name, value, [], cfg))
{
  var e := CounterEnvelope(name, value, [], cfg);
  assume |IntToString(value)| <= 8000;  // extern: no Dafny-visible bound
  BuildPacketFitsInUDP(e);
}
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

To add a new metric type (e.g. `Distribution` already exists; add `Event`):

1. Add a variant to `MetricType` in `Metric.dfy`.
2. Add its suffix to `TypeSuffix`.
3. Add a builder function in `Client.dfy` following the `CounterEnvelope` pattern.
4. Add a test lemma in `test/PacketTests.dfy`.
