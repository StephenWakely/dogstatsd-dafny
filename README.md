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

Target language is **Go**. The extern functions (`RealToString`, `IntToString`)
are implemented in `shim/PacketExterns.go`.

### Prerequisites

- [Dafny 4.x](https://github.com/dafny-lang/dafny/releases) with Go compiler support
- Go 1.21+

### Build

```bash
make build
```

This:
1. Copies `shim/PacketExterns.go` into the generated `src/Packet-go/src/Packet/` directory.
2. Runs `dafny build --target go src/Packet.dfy`, which translates Dafny → Go and
   compiles the whole package (the shim is already in place).

### Run extern unit tests

```bash
make test
```

Tests are in `shim/PacketExterns_test.go`. They verify that `RealToString` and
`IntToString` never emit the DogStatsD wire-format delimiters (`|`, `:`, `,`, `#`)
for representative inputs including zero, negative values, non-terminating decimals
(1/3, 2/3), and large integers.

### Extern shim details

`shim/PacketExterns.go` implements two `{:extern}` functions from `src/Packet.dfy`:

| Function | Contract | Implementation |
|----------|----------|----------------|
| `RealToString(r: real): string` | Non-empty; no `\|`, `:`, `,`, `#` | `_dafny.Real.String()` for terminating decimals; `big.Rat.FloatString(17)` fallback for non-terminating denominators |
| `IntToString(n: int): string` | Non-empty; no `\|`, `:`, `,`, `#` | `_dafny.Int.String()` (decimal digits + optional leading `-`) |

**Non-terminating decimal fallback:** `_dafny.Real.String()` returns `"(N.0 / D.0)"`
when the denominator is not of the form 2^a × 5^b. That form contains `(`, `/`, ` `
which, while not wire-format delimiters, are not clean decimal output. The shim
detects this by checking for a leading `(` and falls back to `big.Rat.FloatString(17)`,
producing a 17-digit decimal approximation with only digits, `.`, and optionally `-`.

## Extending

To add a new metric type (e.g. `Distribution` already exists; add `Event`):

1. Add a variant to `MetricType` in `Metric.dfy`.
2. Add its suffix to `TypeSuffix`.
3. Add a builder function in `Client.dfy` following the `CounterEnvelope` pattern.
4. Add a test lemma in `test/PacketTests.dfy`.
