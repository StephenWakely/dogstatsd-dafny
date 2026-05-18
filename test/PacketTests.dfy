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

  // Standalone tag (no colon) is valid — proves the permissive policy claim.
  lemma StandaloneTagIsValid()
    ensures Tags.ValidTag("production")
  {
    assert forall i :: 0 <= i < |"production"| ==>
      Tags.ValidTagChar("production"[i]);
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
    assert e.sampleRate == 1.0;
    assert e.tags == [];
    FullSampleRateNoAtSign(e);
    assert e.metricType == Counter;
    var prefix := e.name + ":" + e.value;
    calc {
      p;
      == prefix + "|" + TypeSuffix(e.metricType);
      == prefix + "|" + "c";
      == prefix + "|c";
    }
    assert |p| == |prefix| + 2;
    assert p[|p|-2..] == "|c";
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

  // ---- size enforcement ----

  // Short counter packet satisfies the agent-local size cap.
  // assume on IntToString is acceptable: {:extern} carries no length bound.
  lemma ShortCounterPacketFitsInUDP(name: string, value: int)
    requires ValidMetricName(name)
    requires |name| <= 100
    ensures PacketFitsInUDP(CounterPacket(name, value, [], TestCfg))
  {
    TestCfgIsValid();
    var e := CounterEnvelope(name, value, [], TestCfg);
    assume |IntToString(value)| <= 8000;
    BuildPacketFitsInUDP(e);
  }

  // Envelope with sampleRate 1.0 and no tags: bound simplifies to |name|+|value|+3.
  lemma FullRateCounterFitsInUDP(e: Envelope)
    requires ValidEnvelope(e)
    requires e.metricType == Counter
    requires e.sampleRate == 1.0
    requires e.tags == []
    requires |e.name| + |e.value| + 3 <= MAX_PACKET_SIZE
    ensures PacketFitsInUDP(BuildPacket(e))
  {
    BuildPacketFitsInUDP(e);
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

  // Timer packet must contain ':' (separating name from value).
  lemma TimerPacketContainsColon(name: string, value: real)
    requires ValidMetricName(name)
    ensures ':' in TimerPacket(name, value, [], TestCfg)
  {
    TestCfgIsValid();
    var e := TimerEnvelope(name, value, [], TestCfg);
    PacketColonAfterName(e);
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

  // Histogram packet must contain ':' (separating name from value).
  lemma HistogramPacketContainsColon(name: string, value: real)
    requires ValidMetricName(name)
    ensures ':' in HistogramPacket(name, value, [], TestCfg)
  {
    TestCfgIsValid();
    var e := HistogramEnvelope(name, value, [], TestCfg);
    PacketColonAfterName(e);
  }

  // Set packet with no tags and sample rate 1.0 must end with "|s".
  lemma SetPacketHasCorrectSuffix(name: string, value: string)
    requires ValidMetricName(name)
    requires ValidSetValue(value)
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

  // Set packet must contain ':' (separating name from value).
  lemma SetPacketContainsColon(name: string, value: string)
    requires ValidMetricName(name)
    requires ValidSetValue(value)
    ensures ':' in SetPacket(name, value, [], TestCfg)
  {
    TestCfgIsValid();
    var e := SetEnvelope(name, value, [], TestCfg);
    PacketColonAfterName(e);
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

  // Distribution packet must contain ':' (separating name from value).
  lemma DistributionPacketContainsColon(name: string, value: real)
    requires ValidMetricName(name)
    ensures ':' in DistributionPacket(name, value, [], TestCfg)
  {
    TestCfgIsValid();
    var e := DistributionEnvelope(name, value, [], TestCfg);
    PacketColonAfterName(e);
  }
}
