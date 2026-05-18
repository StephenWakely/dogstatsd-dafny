// Extern implementations for {:extern} functions declared in src/Packet.dfy.
// Target language: C# (.NET)
//
// Both RealToString and IntToString live here so the Dafny verifier can treat
// them as assumed postconditions while the C# compiler gets concrete definitions.
//
// Namespace and class name must match Dafny's codegen convention:
//   module Packet  →  namespace Packet / partial class __default
//
// Build: dafny build --target:cs dfyconfig.toml
//   src/Directory.Build.props auto-includes this file — no manual csproj edit needed.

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
        // DogStatsD wire format requires decimal (e.g. "0.5"), not fraction form
        // ("1/2"). BigRational exposes public .num and .den BigInteger fields;
        // we compute the decimal via cast arithmetic. Satisfies |RealToString(r)| > 0
        // because decimal.ToString("G") always produces at least one digit.
        public static Dafny.ISequence<Dafny.Rune> RealToString(Dafny.BigRational r) {
            var result = ((decimal)r.num / (decimal)r.den).ToString("G");
            return Dafny.Sequence<Dafny.Rune>.UnicodeFromString(result);
        }
    }
}
