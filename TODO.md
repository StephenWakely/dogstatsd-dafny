# TODO

Tasks required to get this project to a shippable, fully-verified state.
Ordered roughly by dependency — complete earlier sections before later ones.

---

## 1. Verification: discharge existing lemmas

Several lemma bodies in `src/Packet.dfy` are empty and rely on Dafny's SMT
backend to close the goal automatically. Run `dafny verify` and confirm each
one passes; add `calc` hints wherever it times out.

- [x] `PacketPrefixIsName` — prove `(a + b)[..n] == a` for the name prefix
- [x] `PacketColonAfterName` — prove index `|name|` of the concatenation is `':'`
- [x] `PacketPipeAfterValue` — prove index `|name| + 1 + |value|` is `'|'`
- [x] `PacketTypeAfterPipe` — prove the type-suffix slice equals `TypeSuffix(t)` ✓ discharges automatically via SMT; `{:axiom}` added to extern functions to silence verifier warnings
- [x] `FullSampleRateNoAtSign` — prove the exact packet string when `sampleRate == 1.0` and `tags == []`
- [x] `CounterPacketHasCorrectSuffix` in `test/PacketTests.dfy` — proved via `calc` block: calls `FullSampleRateNoAtSign` to get `p == prefix + "|c"`, then slices `p[|p|-2..]` to extract the suffix
- [x] `TestCfgIsValid` in `test/PacketTests.dfy` — confirmed: Dafny discharges all five `ValidConfig` sub-goals (`|host|>0`, `0<port<65536`, `|namespace|==0`, `ValidTags([])`, `0.0<1.0<=1.0`) from the `const` literal without any manual hint; body remains `{}`

## 2. Spec gaps in existing modules

- [x] **`ApplyNamespace` correctness** (`src/Client.dfy:37`): chose Option A —
  `requires |ns| == 0 || (ValidMetricName(ns) && ns[|ns|-1] == '.')` plus
  `ensures ValidMetricName(ApplyNamespace(ns, name))`. Proven via `ValidMetricNameConcat`.
  `ValidConfig` enforces the same invariant on `cfg.namespace` so all call sites
  satisfy the new `requires` without extra annotation.

- [x] **`ValidValue` is too weak** (`src/Metric.dfy:43`): currently just `|v| > 0`.
  A value containing `'|'` or `':'` would corrupt the packet. Add:
  ```
  forall i :: 0 <= i < |v| ==> v[i] != '|' && v[i] != ':'
  ```
  Then prove `IntToString` and `RealToString` satisfy this stronger contract.
  **Done** — commit `5c5a8ea`. `{:axiom}` added to both extern functions;
  char-exclusion postconditions match the new `ValidValue`.

- [x] **`RealToString` contract tightening** (`src/Packet.dfy:13`): strengthen
  `ensures` to also assert no `'|'`, `':'`, `','`, `'#'` in result, matching
  the new `ValidValue` predicate. Done: `dafny verify src/Packet.dfy` passes
  (15 verified, 0 errors, 0 assumes).

- [ ] **`IntToString` contract tightening** (`src/Packet.dfy:17`): same as above.

- [x] **Tag structural validation** (`src/Tags.dfy`): `ValidTag` accepts any
  non-empty string without forbidden chars — it does not enforce `key:value`
  structure. Decision: keep permissive. Standalone tags (no colon) are valid
  per DogStatsD wire protocol. Rationale documented in comment above `ValidTag`.

## 3. Missing metric type builders

`Client.dfy` exposes `Counter`, `Gauge`, and `Distribution`. Add the remaining types,
each with an `*Envelope` function (verified `ensures ValidEnvelope`) and a
`*Packet` function (verified `ensures |result| > 0`):

- [x] `TimerEnvelope` / `TimerPacket` — value is a duration in milliseconds
- [x] `HistogramEnvelope` / `HistogramPacket`
- [ ] `SetEnvelope` / `SetPacket` — value is an arbitrary string member
- [x] `DistributionEnvelope` / `DistributionPacket` — implemented with `ensures ValidEnvelope` and `ensures |result| > 0`; test lemmas `DistributionPacketHasCorrectSuffix` and `DistributionPacketContainsColon` added

## 4. DogStatsD protocol extensions

The protocol supports two additional payload types not yet modelled:

- [ ] **Service checks** — wire format:
  `_sc|<name>|<status>[|d:<timestamp>][|h:<hostname>][|#<tags>][|m:<message>]`
  - Add `src/ServiceCheck.dfy` with `ServiceCheckStatus` datatype (0–3), a
    `ValidServiceCheck` predicate, `BuildServiceCheckPacket`, and structural
    lemmas mirroring those in `Packet.dfy`

- [ ] **Events** — wire format:
  `_e{<title.len>,<text.len>}:<title>|<text>[|d:...][|h:...][|p:...][|t:...][|#tags]`
  - Add `src/Event.dfy` with `EventPriority` / `EventAlertType` datatypes,
    `ValidEvent`, `BuildEventPacket`, and the proven property that the length
    fields in `_e{n,m}` match `|title|` and `|text|`

## 5. Packet size enforcement ✓

`MAX_PACKET_SIZE` wired up in `src/Packet.dfy`.

- [x] Added predicate `PacketFitsInUDP(p: string)` — `|p| <= MAX_PACKET_SIZE`
- [x] Added lemma `BuildPacketFitsInUDP(e: Envelope)` — callers invoke it when
  concrete component-length bounds are known; chosen over an unconditional
  postcondition on `BuildPacket` to avoid `assume` (extern functions carry no
  length upper-bound in their Dafny contracts)
- [x] `MAX_PACKET_SIZE` comment documents that 8192 is the agent-local
  `dogstatsd_buffer_size` cap; true UDP max of 65507 noted; rationale: agent
  silently drops packets exceeding its buffer, so 8192 is the binding limit
- [x] `test/PacketTests.dfy` adds `ShortCounterPacketFitsInUDP` and
  `FullRateCounterFitsInUDP` lemmas exercising the bound
- [x] No `assume` introduced in `Packet.dfy` (one `assume` in test lemma for
  extern `IntToString` length — unavoidable without a Dafny-visible bound)

## 6. Multi-metric batching ✓

DogStatsD accepts multiple metrics in a single UDP datagram separated by `'\n'`.

- [x] Add `src/Batch.dfy` with:
  - `BuildBatch(packets: seq<string>): string` — newline-joins validated packets
  - `ensures |BuildBatch(packets)| <= MAX_PACKET_SIZE`  (with appropriate `requires`)
  - `lemma BatchContainsAllPackets` — each input packet appears as a substring
    of the batch output
- [x] Add test lemmas for the empty batch and single-element batch edge cases
  (see `test/BatchTests.dfy`)

Remaining gap: `BuildPacket` in `Packet.dfy` does not yet carry
`ensures '\n' !in result`. Add that lemma before passing `BuildPacket` output
directly into `BuildBatch`.

## 7. Extern implementations

`RealToString` and `IntToString` in `Packet.dfy` are `{:extern}`. For the
project to compile and run, supply concrete implementations in the chosen
target language.

- [x] **Decide compilation target**: Go — recorded in `README.md`
- [x] Implement `RealToString` in Go (`shim/PacketExterns.go`); confirmed no
  `'|'` / `':'` / `','` / `'#'` via unit tests in `shim/PacketExterns_test.go`
- [x] Implement `IntToString` in Go; handles negative integers and zero
- [x] Companion shim at `shim/PacketExterns.go`; `make build` copies it into the
  generated Go package before `dafny build --target go`
- [x] C# shim also available: `shim/PacketExterns.cs` uses `Dafny.BigRational.ToString()`
  and `BigInteger.ToString()`; `src/Directory.Build.props` links it automatically

## 8. Transport layer

- [x] Add `src/Transport.dfy` with an abstract `method Send(packet: string)`
  that has `requires |packet| > 0 && |packet| <= MAX_PACKET_SIZE`
- [x] Add connection lifecycle: `Open`, `Send`, `Close` with appropriate
  pre/postconditions (e.g. can only `Send` after `Open` succeeds)
- [x] Decide whether to expose synchronous or async send; document the choice
  (synchronous fire-and-forget, documented in Transport.dfy header comment)
- [x] Add `test/TransportTests.dfy` with lifecycle and closed-socket lemmas
- [x] Implement UDP send in the target-language shim (extern method)
  (shim/transport/TransportExtern.go — Go UDPTransport struct; env var config)

## 9. CI

- [ ] Add `.github/workflows/verify.yml` (or equivalent) that runs
  `dafny verify dfyconfig.toml` on every push and PR
- [ ] Fail CI if verification produces any error or warning
- [ ] Pin the Dafny version in CI to avoid silent spec-breakage on upstream
  verifier changes

## 10. Final polish

- [ ] Run `dafny verify dfyconfig.toml` with zero errors and zero warnings
- [ ] Ensure no `assume` without a `// TODO: prove` comment remains in any `.dfy` file
- [ ] Confirm `README.md` build/verify instructions are accurate against the
  final file layout
- [ ] Add a `CHANGELOG.md` entry or git tag marking the first verifiable release
