// DogStatsD event payload with verified format properties.
//
// Wire format:
//   _e{<title.len>,<text.len>}:<title>|<text>[|d:<ts>][|h:<host>][|p:<prio>][|t:<alert>][|#<tags>]
include "Tags.dfy"

module Event {
  import Tags

  // Extern: serialize an integer as its decimal string representation.
  function {:extern} {:axiom} IntToString(n: int): string
    ensures |IntToString(n)| > 0

  datatype EventPriority =
    | Normal
    | Low

  datatype EventAlertType =
    | Info
    | Success
    | Warning
    | Error

  datatype Ev = Ev(
    title:        string,
    text:         string,
    timestamp:    int,
    hostname:     string,
    priority:     EventPriority,
    alertType:    EventAlertType,
    tags:         seq<string>,
    hasTimestamp: bool,
    hasHostname:  bool,
    hasPriority:  bool,
    hasAlertType: bool
  )

  predicate ValidEvent(ev: Ev) {
    |ev.title| > 0 &&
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
    if ev.hasTimestamp then "|d:" + IntToString(ev.timestamp) else ""
  }

  function HostnameSection(ev: Ev): string {
    if ev.hasHostname then "|h:" + ev.hostname else ""
  }

  function PrioritySection(ev: Ev): string {
    if ev.hasPriority then "|p:" + PriorityString(ev.priority) else ""
  }

  function AlertTypeSection(ev: Ev): string {
    if ev.hasAlertType then "|t:" + AlertTypeString(ev.alertType) else ""
  }

  // Fixed header: "_e{<|title|>,<|text|>}:"
  function EventHeader(ev: Ev): string {
    "_e{" + IntToString(|ev.title|) + "," + IntToString(|ev.text|) + "}:"
  }

  lemma EventHeaderNonEmpty(ev: Ev)
    ensures |EventHeader(ev)| > 0
  {}

  // Complete wire-format event packet.
  function BuildEventPacket(ev: Ev): string
    requires ValidEvent(ev)
  {
    EventHeader(ev) +
    ev.title + "|" + ev.text +
    TimestampSection(ev) +
    HostnameSection(ev) +
    PrioritySection(ev) +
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
  // IntToString(|ev.title|) and IntToString(|ev.text|) at the exact positions
  // implied by the wire format, with correct comma/brace/colon separators.
  lemma LengthFieldsCorrect(ev: Ev)
    requires ValidEvent(ev)
    ensures
      var nStr := IntToString(|ev.title|);
      var mStr := IntToString(|ev.text|);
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
  {}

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
      var hdr      := EventHeader(ev);
      var textStart := |hdr| + |ev.title| + 1;
      BuildEventPacket(ev)[textStart..textStart + |ev.text|] == ev.text
  {}
}
