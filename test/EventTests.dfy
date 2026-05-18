// Proven test lemmas for the Event module.
// Each lemma exercises a structural property; failures indicate broken invariants.
include "../src/Event.dfy"

module EventTests {
  import opened Event
  import Strings
  import Tags

  // ---- fixture ----

  // Minimal valid event: required fields only, all optional fields off.
  const TestEv: Ev := Ev(
    title             := "ping",
    text              := "",
    timestamp         := 0,
    hostname          := "",
    aggregationKey    := "",
    sourceTypeName    := "",
    priority          := Normal,
    alertType         := Info,
    tags              := [],
    hasTimestamp      := false,
    hasHostname       := false,
    hasAggregationKey := false,
    hasSourceTypeName := false,
    hasPriority       := false,
    hasAlertType      := false
  )

  lemma TestEvIsValid()
    ensures ValidEvent(TestEv)
  {
    assert ValidEventString(TestEv.title) by {
      assert TestEv.title[0] != '|';
      assert TestEv.title[1] != '|';
      assert TestEv.title[2] != '|';
      assert TestEv.title[3] != '|';
    }
  }

  // ---- structural tests ----

  lemma TestPacketStartsWithMarker()
    ensures BuildEventPacket(TestEv)[..3] == "_e{"
  {
    TestEvIsValid();
    PacketStartsWithEventMarker(TestEv);
  }

  lemma TestLengthFieldsCorrect()
    ensures
      var nStr := Strings.IntToString(|TestEv.title|);
      BuildEventPacket(TestEv)[3..3 + |nStr|] == nStr
  {
    TestEvIsValid();
    LengthFieldsCorrect(TestEv);
  }

  lemma TestTitleAtOffset()
    ensures
      var hdr := EventHeader(TestEv);
      BuildEventPacket(TestEv)[|hdr|..|hdr| + |TestEv.title|] == TestEv.title
  {
    TestEvIsValid();
    TitleAtCorrectOffset(TestEv);
  }

  lemma TestPipeSeparator()
    ensures
      var hdr := EventHeader(TestEv);
      BuildEventPacket(TestEv)[|hdr| + |TestEv.title|] == '|'
  {
    TestEvIsValid();
    PipeBetweenTitleAndText(TestEv);
  }

  lemma TestTextAtOffset()
    ensures
      var hdr       := EventHeader(TestEv);
      var textStart := |hdr| + |TestEv.title| + 1;
      BuildEventPacket(TestEv)[textStart..textStart + |TestEv.text|] == TestEv.text
  {
    TestEvIsValid();
    TextAtCorrectOffset(TestEv);
  }

  // ---- optional-field independence ----

  // Timestamp section absent when hasTimestamp = false.
  lemma TestNoTimestampSection(ev: Ev)
    requires ValidEvent(ev)
    requires !ev.hasTimestamp
    ensures TimestampSection(ev) == ""
  {}

  // Priority section absent when hasPriority = false.
  lemma TestNoPrioritySection(ev: Ev)
    requires ValidEvent(ev)
    requires !ev.hasPriority
    ensures PrioritySection(ev) == ""
  {}

  // Alert-type section absent when hasAlertType = false.
  lemma TestNoAlertTypeSection(ev: Ev)
    requires ValidEvent(ev)
    requires !ev.hasAlertType
    ensures AlertTypeSection(ev) == ""
  {}

  // Hostname section absent when hasHostname = false.
  lemma TestNoHostnameSection(ev: Ev)
    requires ValidEvent(ev)
    requires !ev.hasHostname
    ensures HostnameSection(ev) == ""
  {}

  // Aggregation-key section absent when hasAggregationKey = false.
  lemma TestNoAggregationKeySection(ev: Ev)
    requires ValidEvent(ev)
    requires !ev.hasAggregationKey
    ensures AggregationKeySection(ev) == ""
  {}

  // Source-type-name section absent when hasSourceTypeName = false.
  lemma TestNoSourceTypeNameSection(ev: Ev)
    requires ValidEvent(ev)
    requires !ev.hasSourceTypeName
    ensures SourceTypeNameSection(ev) == ""
  {}
}
