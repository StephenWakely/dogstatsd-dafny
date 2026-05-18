// Extern implementations for {:extern} functions declared in src/Packet.dfy.
// Target language: C# (.NET)
//
// Both RealToString and IntToString live here so the Dafny verifier can treat
// them as assumed postconditions while the C# compiler gets concrete definitions.
//
// Namespace and class name must match Dafny's codegen convention:
//   module Packet  →  namespace Packet / partial class __default

using System.Numerics;

namespace Packet {
    public partial class __default {
        // IntToString: decimal representation of arbitrary-precision integer.
        // Satisfies ensures |IntToString(n)| > 0 — BigInteger.ToString() is never empty.
        // Output contains only digits and an optional leading '-'; no wire-format
        // special chars ('|', ':', ',', '#').
        public static Dafny.ISequence<Dafny.Rune> IntToString(BigInteger n) {
            return Dafny.Sequence<Dafny.Rune>.UnicodeFromString(n.ToString());
        }

        // RealToString: decimal representation of a rational number.
        // Dafny's BigRational.ToString() returns "numerator/denominator" form, which
        // always has at least one digit, upholding ensures |RealToString(r)| > 0.
        // For display purposes a ratio like "1/4" is acceptable; callers only require
        // a non-empty, wire-safe string.
        public static Dafny.ISequence<Dafny.Rune> RealToString(Dafny.BigRational r) {
            return Dafny.Sequence<Dafny.Rune>.UnicodeFromString(r.ToString());
        }
    }
}
