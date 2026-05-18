// Multi-metric batching for DogStatsD protocol.
// Multiple metrics packed into a single UDP datagram separated by '\n'.

module Batch {

  // Max UDP payload (bytes): IPv4 max (65535) minus IP (20) + UDP (8) headers.
  const MAX_PACKET_SIZE: nat := 65507

  // Single serialized packet fits within one UDP datagram.
  predicate PacketFitsInUDP(p: string) {
    |p| <= MAX_PACKET_SIZE
  }

  // Serialized size of a batch: packet lengths plus '\n' separators.
  function TotalSize(packets: seq<string>): nat
    requires forall i :: 0 <= i < |packets| ==> |packets[i]| > 0
    requires forall i :: 0 <= i < |packets| ==> '\n' !in packets[i]
    decreases |packets|
  {
    if |packets| == 0 then 0
    else if |packets| == 1 then |packets[0]|
    else |packets[0]| + 1 + TotalSize(packets[1..])
  }

  // TotalSize of the tail is strictly smaller when |packets| >= 2.
  lemma TotalSizeTail(packets: seq<string>)
    requires forall i :: 0 <= i < |packets| ==> |packets[i]| > 0
    requires forall i :: 0 <= i < |packets| ==> '\n' !in packets[i]
    requires |packets| >= 2
    ensures TotalSize(packets[1..]) < TotalSize(packets)
  {}

  // Join packets with '\n', producing a single DogStatsD batch datagram.
  // Requires no packet contains '\n': receivers split on '\n', so an embedded
  // newline would corrupt the batch framing.
  function BuildBatch(packets: seq<string>): string
    requires forall i :: 0 <= i < |packets| ==> |packets[i]| > 0
    requires forall i :: 0 <= i < |packets| ==> '\n' !in packets[i]
    requires TotalSize(packets) <= MAX_PACKET_SIZE
    ensures |BuildBatch(packets)| == TotalSize(packets)
    ensures |BuildBatch(packets)| <= MAX_PACKET_SIZE
    decreases |packets|
  {
    if |packets| == 0 then ""
    else if |packets| == 1 then packets[0]
    else
      TotalSizeTail(packets);
      packets[0] + "\n" + BuildBatch(packets[1..])
  }

  // Starting byte offset of packets[i] within the batch datagram.
  ghost function BatchOffset(packets: seq<string>, i: int): nat
    requires forall j :: 0 <= j < |packets| ==> |packets[j]| > 0
    requires forall j :: 0 <= j < |packets| ==> '\n' !in packets[j]
    requires TotalSize(packets) <= MAX_PACKET_SIZE
    requires 0 <= i < |packets|
    decreases i
  {
    if i == 0 then 0
    else
      TotalSizeTail(packets);
      |packets[0]| + 1 + BatchOffset(packets[1..], i - 1)
  }

  // Slice of (a + b) at offset |a| equals the same slice of b.
  lemma ConcatSlice(a: string, b: string, k: int, len: int)
    requires 0 <= k
    requires 0 <= len
    requires k + len <= |b|
    ensures (a + b)[|a| + k .. |a| + k + len] == b[k .. k + len]
  {
    var c := a + b;
    var lhs := c[|a| + k .. |a| + k + len];
    var rhs := b[k .. k + len];
    forall j | 0 <= j < len
      ensures lhs[j] == rhs[j]
    {
      assert lhs[j] == c[|a| + k + j];
      assert c[|a| + k + j] == b[k + j];
      assert rhs[j] == b[k + j];
    }
    assert lhs == rhs;
  }

  // Each input packet appears verbatim in the batch at offset BatchOffset(packets, i).
  lemma BatchContainsAllPackets(packets: seq<string>, i: int)
    requires forall j :: 0 <= j < |packets| ==> |packets[j]| > 0
    requires forall j :: 0 <= j < |packets| ==> '\n' !in packets[j]
    requires TotalSize(packets) <= MAX_PACKET_SIZE
    requires 0 <= i < |packets|
    ensures var k := BatchOffset(packets, i);
            k + |packets[i]| <= |BuildBatch(packets)| &&
            BuildBatch(packets)[k .. k + |packets[i]|] == packets[i]
    decreases |packets|
  {
    var batch := BuildBatch(packets);
    var k     := BatchOffset(packets, i);
    if |packets| == 1 {
      assert i == 0;
      assert k == 0;
      assert batch == packets[0];
      assert batch[0..|packets[0]|] == packets[0];
    } else {
      TotalSizeTail(packets);
      var first     := packets[0];
      var rest      := packets[1..];
      var restBatch := BuildBatch(rest);
      assert batch == first + "\n" + restBatch;
      var prefix := first + "\n";
      assert batch == prefix + restBatch;
      assert |prefix| == |first| + 1;
      if i == 0 {
        assert k == 0;
        assert batch[0..|first|] == first;
      } else {
        var k_rest := BatchOffset(rest, i - 1);
        assert rest[i - 1] == packets[i];
        BatchContainsAllPackets(rest, i - 1);
        assert k_rest + |packets[i]| <= |restBatch|;
        assert restBatch[k_rest .. k_rest + |packets[i]|] == packets[i];
        assert k == |prefix| + k_rest;
        ConcatSlice(prefix, restBatch, k_rest, |packets[i]|);
        assert batch[|prefix| + k_rest .. |prefix| + k_rest + |packets[i]|] == packets[i];
        assert batch[k .. k + |packets[i]|] == packets[i];
      }
    }
  }

  // Edge case: empty batch produces empty string.
  lemma EmptyBatch()
    ensures BuildBatch([]) == ""
  {}

  // Edge case: single-element batch is the packet itself.
  lemma SingleElementBatch(p: string)
    requires |p| > 0
    requires '\n' !in p
    requires |p| <= MAX_PACKET_SIZE
    ensures BuildBatch([p]) == p
  {}
}
