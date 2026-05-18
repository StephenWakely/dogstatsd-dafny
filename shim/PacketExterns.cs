// Extern implementations for {:extern} functions declared in src/Packet.dfy.
// Target language: C# (.NET)
//
// Build:
//   dafny build --target:cs --allow-external-contracts src/Client.dfy
//   # Then add this file to the generated Client.csproj and run: dotnet build src/Client.csproj
//
// Or use the provided build script: ./build.sh

using System.Numerics;

namespace Packet {
    public partial class __default {
        // IntToString: decimal representation of arbitrary-precision integer.
        // Output contains only digits and an optional leading '-'.
        // No '|', ':', ',', or '#' characters — satisfies ValidValue contract.
        public static Dafny.ISequence<Dafny.Rune> IntToString(BigInteger n) {
            return Dafny.Sequence<Dafny.Rune>.UnicodeFromString(n.ToString());
        }

        // RealToString: decimal representation of a rational number.
        // Dafny.BigRational.ToString() emits forms like "3.0", "0.5", "-2.25",
        // or "(3.0 / 7.0)" for non-terminating decimals.
        // None of these forms contain '|', ':', ',', or '#'.
        public static Dafny.ISequence<Dafny.Rune> RealToString(Dafny.BigRational r) {
            return Dafny.Sequence<Dafny.Rune>.UnicodeFromString(r.ToString());
        }
    }
}
