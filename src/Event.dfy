// DogStatsD event payload with verified format properties.
//
// Wire format:
//   _e{<title.len>,<text.len>}:<title>|<text>
//     [|d:<timestamp>][|h:<hostname>][|k:<aggregation_key>]
//     [|p:<priority>][|s:<source_type_name>][|t:<alert_type>][|#<tags>]
include "Strings.dfy"
include "Tags.dfy"

module Event {
  import Strings
  import Tags

  datatype EventPriority =
    | Normal
    | Low

  datatype EventAlertType =
    | Info
    | Success
    | Warning
    | Error

  // '|' is the wire-format field separator and must not appear in any free-text field.
  predicate ValidEventChar(c: char) {
    c != '|'
  }

  predicate ValidEventString(s: string) {
    forall i :: 0 <= i < |s| ==> ValidEventChar(s[i])
  }

  datatype Ev = Ev(
    title:             string,
    text:              string,
    timestamp:         nat,
    hostname:          string,
    aggregationKey:    string,
    sourceTypeName:    string,
    priority:          EventPriority,
    alertType:         EventAlertType,
    tags:              seq<string>,
    hasTimestamp:      bool,
    hasHostname:       bool,
    hasAggregationKey: bool,
    hasSourceTypeName: bool,
    hasPriority:       bool,
    hasAlertType:      bool
  )

  predicate ValidEvent(ev: Ev) {
    |ev.title| > 0 &&
    ValidEventString(ev.title) &&
    ValidEventString(ev.text) &&
    (ev.hasHostname       ==> ValidEventString(ev.hostname)) &&
    (ev.hasAggregationKey ==> ValidEventString(ev.aggregationKey)) &&
    (ev.hasSourceTypeName ==> ValidEventString(ev.sourceTypeName)) &&
    Tags.ValidTags(ev.tags)
  }

  function PriorityString(p: EventPriority): string {
    match p
    case Normal => "normal"
    case Low    => "low"
  }

  function AlertTypeString(a: EventAlertType): string {
    match a
    case Info    => "info"
    case Success => "success"
    case Warning => "warning"
    case Error   => "error"
  }

  function TimestampSection(ev: Ev): string {
    if ev.hasTimestamp then "|d:" + Strings.IntToString(ev.timestamp) else ""
  }

  function HostnameSection(ev: Ev): string {
    if ev.hasHostname then "|h:" + ev.hostname else ""
  }

  function AggregationKeySection(ev: Ev): string {
    if ev.hasAggregationKey then "|k:" + ev.aggregationKey else ""
  }

  function PrioritySection(ev: Ev): string {
    if ev.hasPriority then "|p:" + PriorityString(ev.priority) else ""
  }

  function SourceTypeNameSection(ev: Ev): string {
    if ev.hasSourceTypeName then "|s:" + ev.sourceTypeName else ""
  }

  function AlertTypeSection(ev: Ev): string {
    if ev.hasAlertType then "|t:" + AlertTypeString(ev.alertType) else ""
  }

  // Fixed header: "_e{<|title|>,<|text|>}:"
  function EventHeader(ev: Ev): string {
    "_e{" + Strings.IntToString(|ev.title|) + "," + Strings.IntToString(|ev.text|) + "}:"
  }

  // Complete wire-format event packet.
  function BuildEventPacket(ev: Ev): string
    requires ValidEvent(ev)
  {
    EventHeader(ev) +
    ev.title + "|" + ev.text +
    TimestampSection(ev) +
    HostnameSection(ev) +
    AggregationKeySection(ev) +
    PrioritySection(ev) +
    SourceTypeNameSection(ev) +
    AlertTypeSection(ev) +
    Tags.SerializeTags(ev.tags)
  }

  // --- Verified properties ---

  // Packet always begins with the event marker "_e{".
  lemma PacketStartsWithEventMarker(ev: Ev)
    requires ValidEvent(ev)
    ensures |BuildEventPacket(ev)| >= 3
    ensures BuildEventPacket(ev)[..3] == "_e{"
  {}

  // The title-length and text-length tokens in the header equal
  // Strings.IntToString(|ev.title|) and Strings.IntToString(|ev.text|) at the
  // exact positions implied by the wire format.
  lemma LengthFieldsCorrect(ev: Ev)
    requires ValidEvent(ev)
    ensures
      var nStr := Strings.IntToString(|ev.title|);
      var mStr := Strings.IntToString(|ev.text|);
      // title-length field starts at offset 3 (after "_e{")
      BuildEventPacket(ev)[3..3 + |nStr|]                              == nStr  &&
      // comma separator
      BuildEventPacket(ev)[3 + |nStr|]                                  == ','   &&
      // text-length field
      BuildEventPacket(ev)[3 + |nStr| + 1..3 + |nStr| + 1 + |mStr|]    == mStr  &&
      // closing brace
      BuildEventPacket(ev)[3 + |nStr| + 1 + |mStr|]                     == '}'   &&
      // colon before payload
      BuildEventPacket(ev)[3 + |nStr| + 1 + |mStr| + 1]                 == ':'
  {
    var nStr := Strings.IntToString(|ev.title|);
    var mStr := Strings.IntToString(|ev.text|);
    // Step through the header concatenation so Dafny can resolve slice positions.
    var s1 := "_e{" + nStr;
    var s2 := s1 + ",";
    var s3 := s2 + mStr;
    var hdr := s3 + "}:";
    assert EventHeader(ev) == hdr;
    assert hdr[3..3+|nStr|] == nStr;
    assert hdr[3+|nStr|] == ',';
    assert hdr[3+|nStr|+1..3+|nStr|+1+|mStr|] == mStr;
    assert hdr[3+|nStr|+1+|mStr|] == '}';
    assert hdr[3+|nStr|+1+|mStr|+1] == ':';
  }

  // Title appears immediately after the header.
  lemma TitleAtCorrectOffset(ev: Ev)
    requires ValidEvent(ev)
    ensures
      var hdr := EventHeader(ev);
      BuildEventPacket(ev)[|hdr|..|hdr| + |ev.title|] == ev.title
  {}

  // '|' separator between title and text is at the expected position.
  lemma PipeBetweenTitleAndText(ev: Ev)
    requires ValidEvent(ev)
    ensures
      var hdr := EventHeader(ev);
      |BuildEventPacket(ev)| > |hdr| + |ev.title| &&
      BuildEventPacket(ev)[|hdr| + |ev.title|] == '|'
  {}

  // Text appears immediately after the '|' separator.
  lemma TextAtCorrectOffset(ev: Ev)
    requires ValidEvent(ev)
    ensures
      var hdr       := EventHeader(ev);
      var textStart := |hdr| + |ev.title| + 1;
      BuildEventPacket(ev)[textStart..textStart + |ev.text|] == ev.text
  {}
}
