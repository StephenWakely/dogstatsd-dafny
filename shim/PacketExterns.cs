// Extern implementations for {:extern} functions declared in src/Packet.dfy.
// Target language: C# (.NET)
//
// Build:
//   dafny build --target:cs --allow-external-contracts src/Client.dfy
//   # src/Directory.Build.props auto-includes this file — no manual csproj edit needed.

using System.Numerics;

namespace Packet {
    public partial class __default {
        // IntToString: decimal representation of arbitrary-precision integer.
        // Satisfies ensures |IntToString(n)| > 0 — BigInteger.ToString() is never empty.
        public static Dafny.ISequence<Dafny.Rune> IntToString(BigInteger n) {
            return Dafny.Sequence<Dafny.Rune>.UnicodeFromString(n.ToString());
        }

        // RealToString: decimal representation of a rational number.
        // Satisfies ensures |RealToString(r)| > 0 — BigRational.ToString() is never empty.
        public static Dafny.ISequence<Dafny.Rune> RealToString(Dafny.BigRational r) {
            return Dafny.Sequence<Dafny.Rune>.UnicodeFromString(r.ToString());
        }
    }
}
