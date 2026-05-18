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
  Metric.dfy          — metric types, name / value / sample-rate predicates
  Tags.dfy            — tag validation, join, serialize
  Packet.dfy          — packet builder + structural lemmas
  Client.dfy          — public API (CounterPacket, GaugePacket, …)
  Directory.Build.props — auto-includes shim in MSBuild (no csproj edits needed)
shim/
  PacketExterns.cs    — C# implementations of RealToString and IntToString
test/
  PacketTests.dfy     — proven properties of the packet format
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

## Building with Externs

Two functions in `src/Packet.dfy` are marked `{:extern}`:

| Function | Contract |
|----------|----------|
| `RealToString(r: real): string` | `|result| > 0` |
| `IntToString(n: int): string` | `|result| > 0` |

Both are implemented in `shim/PacketExterns.cs` under `namespace Packet /
class __default` — the naming convention Dafny's C# codegen requires for
module-level extern functions.

### Shim file

```
shim/PacketExterns.cs
```

`src/Directory.Build.props` causes MSBuild to include the shim automatically
whenever `dotnet build` processes the generated `src/Client.csproj`. No manual
`.csproj` edits are needed.

### Build command

```bash
dafny build --target:cs dfyconfig.toml
```

This verifies all sources (42 theorems), translates to C#, and compiles the
shim alongside the generated code. On success the library is written to
`src/Client.dll`.

### Running the compiled binary

The project compiles to a library (`OutputType=Library`). To exercise it from
.NET, reference `src/Client.dll` from a driver project:

```bash
dotnet run --project your-driver/your-driver.csproj
```

Or load the DLL directly in a script:

```csharp
// your-driver/Program.cs
using Client;
// call Client.__default.CounterPacket(...) etc.
```

## Building / compiling (other targets)

Dafny can compile to other target languages. For non-C# targets a matching
shim must be provided separately; the `shim/PacketExterns.cs` file is C#-only.

```bash
# Go (shim must be copied into generated package before go build)
dafny build --target:go src/Client.dfy
```

## Extending

To add a new metric type (e.g. `Distribution` already exists; add `Event`):

1. Add a variant to `MetricType` in `Metric.dfy`.
2. Add its suffix to `TypeSuffix`.
3. Add a builder function in `Client.dfy` following the `CounterEnvelope` pattern.
4. Add a test lemma in `test/PacketTests.dfy`.
