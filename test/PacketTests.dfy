// Dafny test/assertion module for packet construction.
// Each lemma is a proven property; failures here indicate broken invariants.
include "../src/Client.dfy"

module PacketTests {
  import opened Metric
  import opened Packet
  import opened Client
  import Tags

  // ---- fixtures ----

  const TestCfg: Config := Config(
    host        := "localhost",
    port        := 8125,
    namespace   := "",
    defaultTags := [],
    sampleRate  := 1.0
  )

  // Validity of the test config is discharged statically.
  lemma TestCfgIsValid()
    ensures ValidConfig(TestCfg)
  {}

  // ---- tag serialization ----

  lemma EmptyTagsSerializeToEmpty()
    ensures Tags.SerializeTags([]) == ""
  {}

  lemma SingleTagSerializesCorrectly()
    ensures Tags.ValidTag("env:prod")
    // "env:prod" uses only valid chars
  {
    assert forall i :: 0 <= i < |"env:prod"| ==>
      Tags.ValidTagChar("env:prod"[i]);
  }

  // ---- packet structure ----

  // Counter packet with no tags and sample rate 1.0 must end with "|c".
  lemma CounterPacketHasCorrectSuffix(name: string, value: int)
    requires ValidMetricName(name)
    ensures var p := CounterPacket(name, value, [], TestCfg);
            |p| >= 2 && p[|p|-2..] == "|c"
  {
    TestCfgIsValid();
    var e := CounterEnvelope(name, value, [], TestCfg);
    var p  := BuildPacket(e);
    // sampleRate == 1.0, tags == [] => suffix is just TypeSuffix(Counter) = "c"
    assert e.sampleRate == 1.0;
    assert e.tags == [];
    FullSampleRateNoAtSign(e);
  }

  // Gauge packet must contain ':' (separating name from value).
  lemma GaugePacketContainsColon(name: string, value: real)
    requires ValidMetricName(name)
    ensures ':' in GaugePacket(name, value, [], TestCfg)
  {
    TestCfgIsValid();
    var e := GaugeEnvelope(name, value, [], TestCfg);
    PacketColonAfterName(e);
  }

  // Timer packet with no tags and sample rate 1.0 must end with "|ms".
  lemma TimerPacketHasCorrectSuffix(name: string, value: real)
    requires ValidMetricName(name)
    ensures var p := TimerPacket(name, value, [], TestCfg);
            |p| >= 3 && p[|p|-3..] == "|ms"
  {
    TestCfgIsValid();
    var e := TimerEnvelope(name, value, [], TestCfg);
    var p  := BuildPacket(e);
    assert e.sampleRate == 1.0;
    assert e.tags == [];
    FullSampleRateNoAtSign(e);
  }

  // Histogram packet with no tags and sample rate 1.0 must end with "|h".
  lemma HistogramPacketHasCorrectSuffix(name: string, value: real)
    requires ValidMetricName(name)
    ensures var p := HistogramPacket(name, value, [], TestCfg);
            |p| >= 2 && p[|p|-2..] == "|h"
  {
    TestCfgIsValid();
    var e := HistogramEnvelope(name, value, [], TestCfg);
    var p  := BuildPacket(e);
    assert e.sampleRate == 1.0;
    assert e.tags == [];
    FullSampleRateNoAtSign(e);
  }

  // Set packet with no tags and sample rate 1.0 must end with "|s".
  lemma SetPacketHasCorrectSuffix(name: string, value: string)
    requires ValidMetricName(name)
    requires ValidValue(value)
    ensures var p := SetPacket(name, value, [], TestCfg);
            |p| >= 2 && p[|p|-2..] == "|s"
  {
    TestCfgIsValid();
    var e := SetEnvelope(name, value, [], TestCfg);
    var p  := BuildPacket(e);
    assert e.sampleRate == 1.0;
    assert e.tags == [];
    FullSampleRateNoAtSign(e);
  }

  // Distribution packet with no tags and sample rate 1.0 must end with "|d".
  lemma DistributionPacketHasCorrectSuffix(name: string, value: real)
    requires ValidMetricName(name)
    ensures var p := DistributionPacket(name, value, [], TestCfg);
            |p| >= 2 && p[|p|-2..] == "|d"
  {
    TestCfgIsValid();
    var e := DistributionEnvelope(name, value, [], TestCfg);
    var p  := BuildPacket(e);
    assert e.sampleRate == 1.0;
    assert e.tags == [];
    FullSampleRateNoAtSign(e);
  }
}
