# AGENTS.md — guidance for AI agents working on this repo

## What this project is

A Dafny DogStatsD client whose primary deliverable is **machine-checked correctness**,
not just working code. Every non-trivial property should be expressed as a
`requires`/`ensures` clause or a named lemma, and Dafny's verifier must accept it.

## Non-negotiable rules

1. **Never weaken a spec to silence a verification error.**
   If `ensures |BuildPacket(e)| > 0` fails, fix the proof — do not remove the clause.

2. **Never add `assume` without a `// TODO: prove` comment.**
   `assume` short-circuits verification. It is acceptable as a placeholder during
   active development but must be tracked and discharged before a change is merged.

3. **Extern functions must carry meaningful ensures clauses AND `{:axiom}`.**
   `{:extern} {:axiom} function F(): string` is the required form. Without
   `{:axiom}`, Dafny 4.x tries to verify the ensures clause and emits warnings
   (treated as errors in CI) because no body exists. `{:axiom}` silences the
   proof obligation while preserving the contract for callers.

4. **Do not change `ValidMetricName`, `ValidTag`, or `ValidSampleRate` predicates
   without updating every lemma that depends on them.** Run `dafny verify` and
   confirm zero errors before committing.

5. **Test lemmas in `test/PacketTests.dfy` are proofs, not unit tests.**
   They do not run at runtime — they are checked statically. Treat failures as
   compile errors, not flaky tests.

## Module dependency order

```
Metric  →  Tags  →  Packet  →  Client
                ↓              ↑
              Event         PacketTests
                ↑
           EventTests

Batch   (standalone — no dependency on Packet/Client)
  ↑
BatchTests
```

`Batch` is intentionally self-contained. It works on pre-serialized `string`
packets and does not import `Packet` or `Metric`. Only add new dependencies
along the established direction. Circular includes will break Dafny's module
system.

## How to verify

```bash
dafny verify dfyconfig.toml       # verify everything
dafny verify src/Packet.dfy       # verify one file
```

Verification must pass with **zero errors, zero warnings** before any commit.

## Adding a new metric type

1. `src/Metric.dfy` — add variant to `MetricType` datatype.
2. `src/Metric.dfy` — add case to `TypeSuffix`; the `TypeSuffixNonEmpty` lemma
   will discharge automatically.
3. `src/Client.dfy` — add `<Type>Envelope` and `<Type>Packet` functions mirroring
   the `Counter*` pair. Include `ensures ValidEnvelope(...)` on the envelope
   builder.
4. `test/PacketTests.dfy` — add at least one structural lemma proving the packet
   has the correct type suffix.

## Working with Batch.dfy

`src/Batch.dfy` contains three interconnected definitions; keep them in sync:

- `TotalSize(packets)` — computes the serialized byte length including `'\n'`
  separators. Must be called in `BuildBatch` and `BatchOffset` to satisfy
  termination / size bounds.
- `BuildBatch(packets)` — the public function. Its postcondition
  `|BuildBatch(packets)| == TotalSize(packets)` is the bridge that lets
  `BatchContainsAllPackets` reason about slice positions.
- `BatchOffset(packets, i)` — ghost function; must stay consistent with
  `BuildBatch`. If you change the separator or layout, update both.

`ConcatSlice` is a helper lemma proving `(a + b)[|a|+k .. |a|+k+n] == b[k..k+n]`.
It is not exported but is load-bearing for `BatchContainsAllPackets`. Do not
remove it.

Both preconditions — `|packets[i]| > 0` and `'\n' !in packets[i]` — must be
forwarded from any caller that passes output of `BuildPacket` into `BuildBatch`.
`BuildPacket` does not yet carry `ensures '\n' !in result`; add that lemma
before wiring the two modules together.

## Extern implementations

`RealToString` and `IntToString` in `src/Packet.dfy` are `{:extern} {:axiom}`.
When targeting a compiled language, supply implementations in a companion file
(e.g. `shim/PacketExterns.cs` for C#). The implementation must satisfy **both**
postconditions Dafny axiomatises:

1. `|result| > 0` — non-empty output.
2. `forall i :: 0 <= i < |result| ==> result[i] != '|' && result[i] != ':'` —
   no wire-format delimiter characters.

These match `ValidValue`, so any value produced by these functions is accepted
without further proof.

## Style

- One module per file.
- Lemmas go directly after the function they prove properties of.
- `predicate` for boolean specs; `function` for pure computations with a result.
- No `method` in library modules — methods are imperative and cannot appear in
  function bodies. Reserve `method` for I/O drivers (UDP send, etc.).
- Keep `{:extern}` surfaces minimal and documented.
