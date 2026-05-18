using System.Numerics;

namespace test_shim;

// Runtime tests for the C# extern shim (shim/PacketExterns.cs).
// Dafny lemmas verify structural contracts but cannot exercise the C# implementation.
// These tests confirm the shim produces DogStatsD-legal wire output.

public class PacketExternsTests {
    static string RuneSeqToString(Dafny.ISequence<Dafny.Rune> seq) =>
        ((Dafny.Sequence<Dafny.Rune>)seq).ToVerbatimString(false);

    // ---- RealToString ----

    [Theory]
    [InlineData(1, 2, "0.5")]
    [InlineData(1, 4, "0.25")]
    [InlineData(1, 10, "0.1")]
    [InlineData(1, 1, "1")]
    [InlineData(3, 4, "0.75")]
    [InlineData(1, 100, "0.01")]
    public void RealToString_CommonSampleRates_ProducesDecimal(int num, int den, string expected) {
        var r = new Dafny.BigRational(new BigInteger(num), new BigInteger(den));
        var result = RuneSeqToString(Packet.__default.RealToString(r));
        Assert.Equal(expected, result);
    }

    [Fact]
    public void RealToString_ResultNonEmpty() {
        var r = new Dafny.BigRational(new BigInteger(1), new BigInteger(3));
        var result = RuneSeqToString(Packet.__default.RealToString(r));
        Assert.NotEmpty(result);
    }

    [Fact]
    public void RealToString_NoFractionSlash() {
        // Old bug: BigRational.ToString() could produce "(1.0 / 3.0)" for non-power-of-10 den.
        // The shim must never emit '/' in output.
        var r = new Dafny.BigRational(new BigInteger(1), new BigInteger(3));
        var result = RuneSeqToString(Packet.__default.RealToString(r));
        Assert.DoesNotContain("/", result);
        Assert.DoesNotContain("(", result);
    }

    // ---- IntToString ----

    [Theory]
    [InlineData(0, "0")]
    [InlineData(42, "42")]
    [InlineData(-1, "-1")]
    [InlineData(1000000, "1000000")]
    public void IntToString_ProducesDecimal(long n, string expected) {
        var result = RuneSeqToString(Packet.__default.IntToString(new BigInteger(n)));
        Assert.Equal(expected, result);
    }

    [Fact]
    public void IntToString_ResultNonEmpty() {
        var result = RuneSeqToString(Packet.__default.IntToString(BigInteger.Zero));
        Assert.NotEmpty(result);
    }

    [Fact]
    public void IntToString_NoWireFormatChars() {
        // Wire format chars that must not appear in metric values.
        foreach (var n in new long[] { 0, 1, -1, 12345, -9999 }) {
            var result = RuneSeqToString(Packet.__default.IntToString(new BigInteger(n)));
            Assert.DoesNotContain("|", result);
            Assert.DoesNotContain(":", result);
            Assert.DoesNotContain(",", result);
            Assert.DoesNotContain("#", result);
        }
    }
}
