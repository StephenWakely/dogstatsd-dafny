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
  Metric.dfy     — metric types, name / value / sample-rate predicates
  Tags.dfy       — tag validation, join, serialize
  Packet.dfy     — packet builder + structural lemmas
  Transport.dfy  — abstract UDP send interface with connection lifecycle
  Client.dfy     — public API (CounterPacket, GaugePacket, …)
test/
  PacketTests.dfy    — proven properties of the packet format
  TransportTests.dfy — lifecycle and closed-socket invariant proofs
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
   - `BuildPacketFitsInUDP` — packet built from a `ValidEnvelope` satisfies the
     8 192-byte agent limit when field sizes are bounded at the call site.
4. **Trait contracts** (`ITransport`) — connection lifecycle enforced by ghost
   state: `Open` requires closed, `Send` requires open, `Close` requires open.
   `ModelTransport` is a concrete witness that the three contracts are jointly
   satisfiable. `CannotSendOnClosedSocket` statically proves a closed socket
   cannot be passed to `Send`.

Three groups of declarations are marked `{:extern}`: `RealToString` and
`IntToString` (in `Packet.dfy`) and the `UDPTransport` class — `Open`, `Send`,
`Close` — (in `Transport.dfy`). Their contracts are assumed via `{:axiom}` and
enforced at every call site; Go implementations live in the `shim/` tree.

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

Target language is **Go**. Packet externs (`RealToString`, `IntToString`) are in
`shim/PacketExterns.go`; transport externs (`UDPTransport`) are in
`shim/transport/TransportExtern.go`.

### Prerequisites

- [Dafny 4.x](https://github.com/dafny-lang/dafny/releases) with Go compiler support
- Go 1.21+

### Build

```bash
make build
```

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
real UDP-socket implementation.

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

To add a new metric type (e.g. `Distribution` already exists; add `Event`):

1. Add a variant to `MetricType` in `Metric.dfy`.
2. Add its suffix to `TypeSuffix`.
3. Add a builder function in `Client.dfy` following the `CounterEnvelope` pattern.
4. Add a test lemma in `test/PacketTests.dfy`.

To add a concrete transport backend:

1. Implement `ITransport` in your target language via `{:extern}`.
2. Ensure the extern `Send` body only runs when `isOpen` (Dafny's precondition
   guarantees this statically; the shim can assert it at runtime as a sanity check).
3. Add the shim file alongside the compiled output and link it during `dafny build`.
