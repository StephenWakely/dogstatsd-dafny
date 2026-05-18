# Changelog

## v0.1.0 — 2026-05-18

First verifiable release.

### Status
- `dafny verify dfyconfig.toml` → 42 verified, 0 errors, 0 warnings.
- All lemmas discharged by Dafny's SMT backend (Z3). No remaining proof obligations.
- No bare `assume` statements in any `.dfy` file.

### What's included
- **`src/Metric.dfy`** — metric types, name/value/sample-rate predicates, `TypeSuffix` with non-empty lemma.
- **`src/Tags.dfy`** — tag validation, `JoinTags`, `SerializeTags` with proven structural lemmas.
- **`src/Packet.dfy`** — `BuildPacket` with verified format properties (`PacketColonAfterName`, `PacketPipeAfterValue`, `PacketTypeAfterPipe`, `FullSampleRateNoAtSign`). Extern shims `RealToString` / `IntToString` annotated `{:extern} {:axiom}`.
- **`src/Client.dfy`** — public API: `CounterEnvelope`, `GaugeEnvelope`, `CounterPacket`, `GaugePacket`, each carrying `ensures ValidEnvelope(...)` or `ensures |...| > 0`.
- **`test/PacketTests.dfy`** — proven properties: correct suffix, colon presence, tag serialization.
- **`dfyconfig.toml`** — project file with `includes` glob and `warn-shadowing`.
