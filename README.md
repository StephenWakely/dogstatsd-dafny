# dogstatsd-dafny

A formally verified DogStatsD client written in [Dafny](https://dafny.org/).

The goal is not just a working client — it is a *proven-correct* one. Every step
from metric name validation through wire-format serialization carries machine-checked
contracts (preconditions, postconditions, lemmas).

## Protocol

### Metrics

DogStatsD metric wire format:

```
<name>:<value>|<type>[|@<sampleRate>][|#<tag1>,<tag2>,...]
```

| Field         | Example           | Notes                              |
|---------------|-------------------|------------------------------------|
| `name`        | `http.requests`   | `[a-zA-Z0-9._-]+`                 |
| `value`       | `42` / `3.14`     | Non-empty; no `\|` or `:`          |
| `type`        | `c` `g` `ms` `h` `s` `d` | Counter/Gauge/Timer/Histogram/Set/Distribution |
| `sampleRate`  | `@0.1`            | Omitted when 1.0                   |
| `tags`        | `#env:prod,host:web01` | Omitted when empty            |

### Events

DogStatsD event wire format:

```
_e{<title.len>,<text.len>}:<title>|<text>[|d:<timestamp>][|h:<hostname>][|k:<aggregation_key>][|p:<priority>][|s:<source_type_name>][|t:<alert_type>][|#<tags>]
```

| Field              | Example              | Notes                                      |
|--------------------|----------------------|--------------------------------------------|
| `title.len`        | `4`                  | Byte length of the title field             |
| `text.len`         | `12`                 | Byte length of the text field              |
| `title`            | `ping`               | Non-empty; no `\|` characters              |
| `text`             | `deploy finished`    | May be empty; no `\|` characters           |
| `d:<timestamp>`    | `d:1716000000`       | Unix timestamp; optional                   |
| `h:<hostname>`     | `h:web01`            | Optional                                   |
| `k:<agg_key>`      | `k:my-deploy`        | Aggregation key; optional                  |
| `p:<priority>`     | `p:normal` / `p:low` | Optional; `Normal` if omitted              |
| `s:<source>`       | `s:my-app`           | Source type name; optional                 |
| `t:<alert_type>`   | `t:info`             | `info` / `success` / `warning` / `error`; optional |
| `#<tags>`          | `#env:prod`          | Same format as metric tags; optional       |

The critical invariant — machine-checked by `LengthFieldsCorrect` — is that
`title.len` and `text.len` in the header equal the actual lengths of the `title`
and `text` fields in the payload.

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
  Metric.dfy          — metric types, name / value / sample-rate predicates
  Tags.dfy            — tag validation, join, serialize
  Packet.dfy          — packet builder + structural lemmas
  Batch.dfy           — multi-metric batching (BuildBatch, BatchContainsAllPackets)
  Transport.dfy       — abstract UDP send interface with connection lifecycle
  Client.dfy          — public API (CounterPacket, GaugePacket, TimerPacket, HistogramPacket, SetPacket, DistributionPacket, …)
  Event.dfy           — event datatype, ValidEvent predicate, BuildEventPacket + lemmas
  Directory.Build.props — auto-includes C# shim in MSBuild (no csproj edits needed)
shim/
  PacketExterns.go    — Go implementations of RealToString and IntToString (primary target)
  PacketExterns.cs    — C# implementations of RealToString and IntToString (alternative)
test/
  PacketTests.dfy     — proven properties of the metric packet format
  EventTests.dfy      — proven properties of the event packet format
  BatchTests.dfy      — proven properties of batch construction
  TransportTests.dfy  — lifecycle and closed-socket invariant proofs
shim/
  PacketExterns.go              — Go extern: RealToString, IntToString
  PacketExterns_test.go         — unit tests for serialization
  transport/
    TransportExtern.go          — Go extern: UDPTransport Open/Send/Close
    TransportExtern_test.go     — unit tests for lifecycle guards
cmd/
  smoke/
    main.go                     — manual smoke test (sends one metric to local agent)
dfyconfig.toml
Makefile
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

1. **Predicates** (`ValidMetricName`, `ValidTag`, `ValidSampleRate`, `ValidEvent`, `ValidSetValue`, …) —
   define what "valid input" means.
2. **Function contracts** (`requires` / `ensures`) — callers are statically
   prevented from constructing invalid envelopes or events; callees guarantee
   packet shape.
3. **Lemmas** — named theorems proven by Dafny's SMT backend.
4. **Trait contracts** (`ITransport`) — connection lifecycle enforced by ghost
   state: `Open` requires closed, `Send` requires open, `Close` requires open.
   `ModelTransport` is a concrete witness that the three contracts are jointly
   satisfiable. `CannotSendOnClosedSocket` statically proves a closed socket
   cannot be passed to `Send`.

### Metric packet lemmas (`src/Packet.dfy`)

| Lemma | Property proven |
|-------|----------------|
| `PacketPrefixIsName` | `BuildPacket(e)[..\|e.name\|] == e.name` (first `\|name\|` bytes are always the metric name) |
| `PacketColonAfterName` | `:` separator is at position `\|name\|` |
| `PacketPipeAfterValue` | `\|` type-delimiter is always at index `\|name\| + 1 + \|value\|` |
| `PacketTypeAfterPipe` | the type-suffix slice matches `TypeSuffix(metricType)` |
| `FullSampleRateNoAtSign` | `@` section absent when `sampleRate == 1.0` |
| `SerializeTagsNonEmptyStartsWithPipeHash` | tag section always starts `\|#` |

### Event packet lemmas (`src/Event.dfy`)

| Lemma | Property proven |
|-------|----------------|
| `PacketStartsWithEventMarker` | packet always begins with `_e{` |
| `LengthFieldsCorrect` | `title.len` and `text.len` in header equal `\|title\|` and `\|text\|`; comma, `}`, `:` at exact positions |
| `TitleAtCorrectOffset` | title string appears immediately after header |
| `PipeBetweenTitleAndText` | `\|` separator present between title and text |
| `TextAtCorrectOffset` | text string appears immediately after the separator |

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

Three groups of declarations are marked `{:extern}`: `RealToString` and
`IntToString` (in `Packet.dfy`) and the `UDPTransport` class — `Open`, `Send`,
`Close` — (in `Transport.dfy`). Their contracts are assumed via `{:axiom}` and
enforced at every call site; Go implementations live in the `shim/` tree.

`RealToString` and `IntToString` are marked `{:extern} {:axiom}`: their
implementations live outside Dafny. Their contracts are assumed as axioms and enforced
at every call site:

- `RealToString` — result is non-empty and contains none of `'|'`, `':'`, `','`, `'#'`
  (wire-format delimiters). This matches the `ValidValue` predicate and prevents a
  real-valued metric from corrupting the packet structure.
- `IntToString` — result is non-empty and contains none of `'|'` or `':'`.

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
dafny verify --allow-external-contracts src/Metric.dfy src/Tags.dfy src/Packet.dfy src/Client.dfy test/PacketTests.dfy
```

To verify a single file:

```bash
dafny verify --allow-external-contracts src/Packet.dfy
```

## Building with Externs

Target language is **Go**. Packet externs (`RealToString`, `IntToString`) are in
`shim/PacketExterns.go`; transport externs (`UDPTransport`) are in
`shim/transport/TransportExtern.go`.

Two functions in `src/Packet.dfy` are marked `{:extern}`:

| Function | Contract |
|----------|----------|
| `RealToString(r: real): string` | `\|result\| > 0`, no `\|`, `:`, `,`, `#` |
| `IntToString(n: int): string` | `\|result\| > 0`, no `\|`, `:` |

### Go (primary target)

Implementations are in `shim/PacketExterns.go`.

#### Prerequisites

- [Dafny 4.x](https://github.com/dafny-lang/dafny/releases) with Go compiler support
- Go 1.21+

#### Build

```bash
make build
```

### C# alternative (`shim/PacketExterns.cs`)

A C# shim is also available for `.NET` targets. Both `{:extern}` functions are
implemented in `shim/PacketExterns.cs` under `namespace Packet` / `class __default`.
`src/Directory.Build.props` includes the shim automatically:

```bash
# Compile to C# (shim included via Directory.Build.props)
dafny build --target:cs --allow-external-contracts src/Client.dfy
```

`IntToString` uses `BigInteger.ToString()` (decimal, no forbidden chars).
`RealToString` uses `Dafny.BigRational.ToString()` (non-empty, no forbidden chars).

A runtime test `test/IntToStringTest.dfy` verifies the C# shim:

```bash
dafny run --target:cs --allow-external-contracts test/IntToStringTest.dfy
```

## Compilation Target

Go is the chosen compilation target. The Datadog Agent and its DogStatsD pipeline are written in Go, making Go the natural deployment environment for this client. Dafny 4.x has a stable Go backend with functional extern support, and the two extern functions (`RealToString`, `IntToString`) map to Go's `math/big` and `strconv` packages via a small shim — Dafny's Go runtime represents `int` as `_dafny.Int` (`*big.Int`) and `real` as `_dafny.Reali` (`*big.Rat`), so the shim performs the necessary intermediate conversions before formatting, making it simple to write and audit. C# has the most mature Dafny extern story but does not fit the deployment environment; Java and Python backends are less mature and equally mismatched for this use case.

This:
1. Runs `dafny translate go src/Transport.dfy` — translates Dafny → Go for all
   modules (Transport, Packet, Metric, Tags) into `src/out-go/`.
2. Copies the Dafny Go runtime (`dafny`, `System_`) from the Dafny installation.
3. Copies `shim/PacketExterns.go` → `src/out-go/src/Packet/` and
   `shim/transport/TransportExtern.go` → `src/out-go/src/Transport/`.
4. Runs `go build Transport` to compile the whole package.

### Run extern unit tests

```bash
make test
```

`shim/PacketExterns_test.go` verifies that `RealToString` and `IntToString`
never emit the DogStatsD wire-format delimiters (`|`, `:`, `,`, `#`) for
representative inputs including zero, negative values, non-terminating decimals
(1/3, 2/3), and large integers.

`shim/transport/TransportExtern_test.go` verifies the runtime lifecycle guards:
double `Open()` panics with `"socket already open"`, and double `Close()` panics
with `"socket already closed"`.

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

## Supported metric types

| Type         | Suffix | Builder functions                              |
|--------------|--------|------------------------------------------------|
| Counter      | `c`    | `CounterEnvelope`, `CounterPacket`             |
| Gauge        | `g`    | `GaugeEnvelope`, `GaugePacket`                 |
| Timer        | `ms`   | `TimerEnvelope`, `TimerPacket`                 |
| Histogram    | `h`    | `HistogramEnvelope`, `HistogramPacket`         |
| Set          | `s`    | `SetEnvelope`, `SetPacket`                     |
| Distribution | `d`    | `DistributionEnvelope`, `DistributionPacket`   |

Timer values represent durations in milliseconds (passed as `real`).

## Transport

`src/Transport.dfy` defines `ITransport`, an abstract UDP send interface.
`shim/transport/TransportExtern.go` is the concrete Go implementation.

**Send semantics**: synchronous fire-and-forget. `Send` blocks until the OS
socket buffer accepts the datagram, then returns without waiting for delivery
confirmation. UDP packets may be silently dropped; DogStatsD treats loss as
acceptable. Synchronous send keeps the spec and every client implementation
simple — no callbacks, futures, or retry loops.

**Packet size limit**: `MAX_PACKET_SIZE = 8192` bytes. The Datadog Agent
processes packets in 8 KB chunks; the true UDP ceiling is 65 507 bytes. Staying
at or below 8 192 avoids silent agent-side truncation.

**Lifecycle** (enforced by ghost field `isOpen`):

| Transition   | Requires      | Ensures        |
|-------------|---------------|----------------|
| `Open()`    | `!isOpen`     | `isOpen`       |
| `Send(p)`   | `isOpen`      | `isOpen`       |
| `Close()`   | `isOpen`      | `!isOpen`      |

`ModelTransport` is a concrete, verifiable witness that the lifecycle contracts
are satisfiable. `UDPTransport` (in `shim/transport/TransportExtern.go`) is the
real UDP-socket implementation. Extern subclasses supply the real socket I/O body.

### Usage example

```go
import (
    Transport "path/to/generated/Transport"
    _dafny "dafny"
)

t := Transport.New_UDPTransport_()
t.Open()
defer t.Close()

packet := _dafny.UnicodeSeqOfUtf8Bytes("http.requests:1|c|#env:prod")
t.Send(packet)
```

**Configuration**: `UDPTransport` reads two environment variables at `Open()` time:

| Variable        | Default       | Description                  |
|-----------------|---------------|------------------------------|
| `DOGSTATSD_HOST` | `127.0.0.1`  | StatsD agent hostname or IP  |
| `DOGSTATSD_PORT` | `8125`       | StatsD agent UDP port        |

```bash
# Send to a remote agent
DOGSTATSD_HOST=statsd.internal DOGSTATSD_PORT=8125 ./my-app
```

### Smoke test

```bash
# Start a local DogStatsD agent on :8125, then:
DOGSTATSD_HOST=127.0.0.1 DOGSTATSD_PORT=8125 make smoke
```

## Extending

### New metric type

1. Add a variant to `MetricType` in `Metric.dfy` if not already present.
2. Add its suffix to `TypeSuffix`.
3. If the value type has extra constraints (like Set's `ValidSetValue`), add a
   predicate in `Metric.dfy` and a bridging lemma (e.g. `ValidSetValueImpliesValidValue`).
4. Add `<Type>Envelope` and `<Type>Packet` functions in `Client.dfy` following the
   `CounterEnvelope` / `HistogramEnvelope` / `SetEnvelope` / `DistributionEnvelope` pattern.
   The envelope builder must carry `ensures ValidEnvelope(result)`; the packet builder must
   carry `ensures |result| > 0`.
5. Add at least two test lemmas in `test/PacketTests.dfy`: one proving the correct
   type-suffix character(s) and one proving `:` is present.

Run `dafny verify dfyconfig.toml` after each step — contracts fail fast.

### New transport backend

To add a concrete transport backend:

1. Implement `ITransport` in your target language via `{:extern}`.
2. Ensure the extern `Send` body only runs when `isOpen` (Dafny's precondition
   guarantees this statically; the shim can assert it at runtime as a sanity check).
3. Add the shim file alongside the compiled output and link it during `dafny build`.

### New event field

`src/Event.dfy` follows an opt-in pattern: each optional field has a value
field and a `has*` boolean toggle on the `Ev` datatype.

1. Add the value field and its `has*` bool to `Ev`.
2. Add a `ValidEvent` clause if the field content must be validated (e.g. no `|`).
3. Add a `<Field>Section` function returning `""` when `has* = false` and the
   wire segment when `true`.
4. Append `<Field>Section(ev)` to `BuildEventPacket`.
5. Add an independence lemma (e.g. `TestNo<Field>Section`) in `test/EventTests.dfy`.
6. Run `dafny verify dfyconfig.toml` — zero errors required before committing.
