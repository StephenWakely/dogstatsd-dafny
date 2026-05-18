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
dafny verify --allow-external-contracts src/Metric.dfy src/Tags.dfy src/Packet.dfy src/Client.dfy test/PacketTests.dfy
```

To verify a single file:

```bash
dafny verify --allow-external-contracts src/Packet.dfy
```

## Building / compiling

The compilation target is **C# (.NET)**. Extern implementations for
`RealToString` and `IntToString` live in `shim/PacketExterns.cs`.
`src/Directory.Build.props` arranges for the shim to be included automatically
in the MSBuild project that Dafny generates.

```bash
# Compile to C# (shim included via Directory.Build.props)
dafny build --target:cs --allow-external-contracts src/Client.dfy
```

The `--allow-external-contracts` flag tells Dafny's verifier that the extern
postconditions are trusted (the shim upholds them by construction).

## C# extern shim (`shim/PacketExterns.cs`)

Both `{:extern}` functions declared in `src/Packet.dfy` are implemented in
`shim/PacketExterns.cs` under `namespace Packet` / `class __default` (the
naming convention Dafny requires for top-level module externs).

### `IntToString`

```csharp
public static Dafny.ISequence<Dafny.Rune> IntToString(BigInteger n)
    => Dafny.Sequence<Dafny.Rune>.UnicodeFromString(n.ToString());
```

`System.Numerics.BigInteger.ToString()` produces standard decimal notation:

| Input | Output |
|-------|--------|
| `0` | `"0"` |
| `1` | `"1"` |
| `-1` | `"-1"` |
| `-100` | `"-100"` |
| `9223372036854775807` (2⁶³−1) | `"9223372036854775807"` |

The output never contains `'|'`, `':'`, `','`, or `'#'`, satisfying the
tightened Dafny spec. The result is always non-empty, upholding
`ensures |IntToString(n)| > 0`.

### `RealToString`

```csharp
public static Dafny.ISequence<Dafny.Rune> RealToString(Dafny.BigRational r)
    => Dafny.Sequence<Dafny.Rune>.UnicodeFromString(r.ToString());
```

`Dafny.BigRational.ToString()` produces `"numerator/denominator"` for
non-integer values and a plain decimal string for integers. The result is
always non-empty, satisfying `ensures |RealToString(r)| > 0`.

### Wiring

`src/Directory.Build.props` adds `shim/PacketExterns.cs` to the Compile item
group of every MSBuild project under `src/`. The shim is therefore included
automatically by `dafny build` — no manual `.csproj` edits required.

## Running the runtime tests

`test/IntToStringTest.dfy` is an executable Dafny program that exercises
`IntToString` against all acceptance-criteria inputs and checks that no
forbidden characters appear in any result.

```bash
# Build and run the IntToString runtime tests
dafny run --target:cs --allow-external-contracts test/IntToStringTest.dfy
```

Expected output:

```
IntToString: all tests passed
```

## Extending

To add a new metric type (e.g. `Distribution` already exists; add `Event`):

1. Add a variant to `MetricType` in `Metric.dfy`.
2. Add its suffix to `TypeSuffix`.
3. Add a builder function in `Client.dfy` following the `CounterEnvelope` pattern.
4. Add a test lemma in `test/PacketTests.dfy`.
