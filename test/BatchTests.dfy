// Dafny test/assertion module for batch construction.
// Each lemma is a proven property; failures indicate broken invariants.
include "../src/Batch.dfy"

module BatchTests {
  import opened Batch

  // Empty input produces empty string.
  lemma EmptyBatchTest()
    ensures BuildBatch([]) == ""
  {}

  // Single packet: output equals the input.
  lemma SinglePacketTest()
    ensures BuildBatch(["metric:1|c"]) == "metric:1|c"
  {}

  // Two-packet batch: second packet starts at offset |first| + 1.
  lemma TwoPacketOffsetTest()
    ensures var packets := ["foo:1|c", "bar:2|g"];
            BatchOffset(packets, 1) == |"foo:1|c"| + 1
  {}

  // BatchContainsAllPackets on a two-element sequence.
  lemma TwoPacketContainsAllTest()
    ensures var packets := ["foo:1|c", "bar:2|g"];
            var k0    := BatchOffset(packets, 0);
            var k1    := BatchOffset(packets, 1);
            var batch := BuildBatch(packets);
            batch[k0 .. k0 + |"foo:1|c"|] == "foo:1|c" &&
            batch[k1 .. k1 + |"bar:2|g"|] == "bar:2|g"
  {
    var packets := ["foo:1|c", "bar:2|g"];
    BatchContainsAllPackets(packets, 0);
    BatchContainsAllPackets(packets, 1);
  }
}
