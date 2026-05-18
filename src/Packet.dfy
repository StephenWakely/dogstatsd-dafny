// DogStatsD packet serialization with verified format properties.
//
// Wire format: <name>:<value>|<type>[|@<sampleRate>][|#<tag1>,<tag2>,...]
include "Metric.dfy"
include "Tags.dfy"

module Packet {
  import opened Metric
  import Tags

  // Extern: serialize a real value as its decimal string representation.
  // Verified separately; the ensures clause is the contract we rely on.
  function {:extern} {:axiom} RealToString(r: real): string
    ensures |RealToString(r)| > 0
    ensures forall i :: 0 <= i < |RealToString(r)| ==> RealToString(r)[i] != '|' && RealToString(r)[i] != ':' && RealToString(r)[i] != ',' && RealToString(r)[i] != '#'

  // Extern: serialize an integer as its decimal string representation.
  function {:extern} {:axiom} IntToString(n: int): string
    ensures |IntToString(n)| > 0
    ensures forall i :: 0 <= i < |IntToString(n)| ==> IntToString(n)[i] != '|' && IntToString(n)[i] != ':' && IntToString(n)[i] != ',' && IntToString(n)[i] != '#'


  // "|@<rate>" section; omitted when sample rate is 1.0 (no sampling).
  function SampleRateSection(r: real): string
    requires ValidSampleRate(r)
  {
    if r == 1.0 then ""
    else "|@" + RealToString(r)
  }

  datatype Envelope = Envelope(
    name:       string,
    value:      string,
    metricType: MetricType,
    sampleRate: real,
    tags:       seq<string>
  )

  predicate ValidEnvelope(e: Envelope) {
    ValidMetricName(e.name) &&
    ValidValue(e.value) &&
    ValidSampleRate(e.sampleRate) &&
    Tags.ValidTags(e.tags)
  }

  // Build the complete packet string.
  function BuildPacket(e: Envelope): string
    requires ValidEnvelope(e)
  {
    e.name + ":" + e.value + "|" + TypeSuffix(e.metricType) +
    SampleRateSection(e.sampleRate) +
    Tags.SerializeTags(e.tags)
  }

  // --- Verified properties of BuildPacket ---

  lemma PacketNonEmpty(e: Envelope)
    requires ValidEnvelope(e)
    ensures |BuildPacket(e)| > 0
  {
    assert |e.name| > 0;
  }

  lemma PacketPrefixIsName(e: Envelope)
    requires ValidEnvelope(e)
    ensures BuildPacket(e)[..|e.name|] == e.name
  {}

  lemma PacketColonAfterName(e: Envelope)
    requires ValidEnvelope(e)
    ensures |BuildPacket(e)| > |e.name|
    ensures BuildPacket(e)[|e.name|] == ':'
  {}

  lemma PacketPipeAfterValue(e: Envelope)
    requires ValidEnvelope(e)
    // Position of the '|' that separates value from type suffix.
    ensures |BuildPacket(e)| > |e.name| + 1 + |e.value|
    ensures BuildPacket(e)[|e.name| + 1 + |e.value|] == '|'
  {}

  lemma PacketTypeAfterPipe(e: Envelope)
    requires ValidEnvelope(e)
    ensures var pipePos := |e.name| + 1 + |e.value|;
            BuildPacket(e)[pipePos + 1 .. pipePos + 1 + |TypeSuffix(e.metricType)|]
              == TypeSuffix(e.metricType)
  {}

  // When sample rate is 1.0 the "@" section is absent from the packet.
  lemma FullSampleRateNoAtSign(e: Envelope)
    requires ValidEnvelope(e)
    requires e.sampleRate == 1.0
    requires |e.tags| == 0
    ensures BuildPacket(e) ==
            e.name + ":" + e.value + "|" + TypeSuffix(e.metricType)
  {}
}
