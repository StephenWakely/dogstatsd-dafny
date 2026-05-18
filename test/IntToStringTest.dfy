// Runtime tests for IntToString extern shim.
// Verifies correct output for: 0, 1, -1, -100, large positive integer.
include "../src/Packet.dfy"

module IntToStringTest {
  import opened Packet

  method Main() {
    // Each case: call IntToString, verify output matches expected decimal string.
    var r0 := IntToString(0);
    expect r0 == "0", "IntToString(0) failed";

    var r1 := IntToString(1);
    expect r1 == "1", "IntToString(1) failed";

    var rn1 := IntToString(-1);
    expect rn1 == "-1", "IntToString(-1) failed";

    var rn100 := IntToString(-100);
    expect rn100 == "-100", "IntToString(-100) failed";

    // Large positive: 2^63 - 1 = 9223372036854775807
    var rmax := IntToString(9223372036854775807);
    expect rmax == "9223372036854775807", "IntToString(maxint64) failed";

    // No forbidden characters in any result
    var results := [r0, r1, rn1, rn100, rmax];
    var i := 0;
    while i < |results|
      invariant 0 <= i <= |results|
    {
      var s := results[i];
      var j := 0;
      while j < |s|
        invariant 0 <= j <= |s|
      {
        expect s[j] != '|', "forbidden char '|' in output";
        expect s[j] != ':', "forbidden char ':' in output";
        expect s[j] != ',', "forbidden char ',' in output";
        expect s[j] != '#', "forbidden char '#' in output";
        j := j + 1;
      }
      i := i + 1;
    }

    print "IntToString: all tests passed\n";
  }
}
