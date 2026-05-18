# Verification Notes — PacketColonAfterName

## Lemma

```dafny
lemma PacketColonAfterName(e: Envelope)
  requires ValidEnvelope(e)
  ensures |BuildPacket(e)| > |e.name|
  ensures BuildPacket(e)[|e.name|] == ':'
{}
```

**Location:** `src/Packet.dfy`

## What it proves

`BuildPacket` produces:

```
e.name + ":" + e.value + "|" + TypeSuffix(...) + ...
```

The lemma asserts that position `|e.name|` in this string is always `':'`.
Two goals:

1. Packet longer than name — trivially follows from `ValidValue(e.value)` (`|value| > 0`)
   and `ValidMetricName(e.name)` (`|name| > 0`), so at least `name + ":"` exists.
2. Character at `|name|` is `':'` — Dafny's sequence concatenation axioms let the SMT
   backend resolve `(a + b)[|a|] == b[0]` automatically. Since `b = ":" + ...`, `b[0] == ':'`.

## Why the body is empty

Dafny's built-in sequence reasoning handles single-character indexing into concatenations
without explicit hints. Z3 closes both goals automatically within the default rlimit.

## Blocker that was fixed

The extern functions `RealToString` and `IntToString` originally lacked `{:axiom}`:

```dafny
// Before — Dafny attempted (and failed) to verify the ensures clause body-free
function {:extern} RealToString(r: real): string
  ensures |RealToString(r)| > 0
```

Without `{:axiom}`, the verifier emitted a post-condition violation for the extern stub,
which cascaded into failures across `BuildPacket` callers. Adding `{:axiom}` tells the
verifier to trust the ensures clause as an axiom (no body needed):

```dafny
function {:extern} {:axiom} RealToString(r: real): string
  ensures |RealToString(r)| > 0
```

Commit `2bea400` applied this fix. After that, `dafny verify src/Packet.dfy` reports:

```
Dafny program verifier finished with 15 verified, 0 errors
```

## No calc block needed

SMT closed the goal without timeout. No `calc` hint required.

## No assume introduced

The fix uses `{:axiom}` on extern functions, which is the correct Dafny mechanism for
trusting an unverifiable implementation contract. It is distinct from `assume`, which
would suppress a proof obligation inside a verified function body.
