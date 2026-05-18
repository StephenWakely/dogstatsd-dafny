// DogStatsD service check serialization with verified format properties.
//
// Wire format: _sc|<name>|<status>[|d:<timestamp>][|h:<hostname>][|#<tags>][|m:<message>]
include "Tags.dfy"

module ServiceCheck {
  import Tags

  // Extern: serialize an integer as its decimal string representation.
  function {:extern} {:axiom} IntToString(n: int): string
    ensures |IntToString(n)| > 0

  datatype ServiceCheckStatus = OK | WARNING | CRITICAL | UNKNOWN

  // Map status to its wire-format digit string.
  function StatusDigit(s: ServiceCheckStatus): string {
    match s {
      case OK       => "0"
      case WARNING  => "1"
      case CRITICAL => "2"
      case UNKNOWN  => "3"
    }
  }

  lemma StatusDigitIsOne(s: ServiceCheckStatus)
    ensures |StatusDigit(s)| == 1
  {}

  datatype Option<T> = None | Some(value: T)

  predicate ValidNameChar(c: char) {
    ('a' <= c <= 'z') || ('A' <= c <= 'Z') || ('0' <= c <= '9') ||
    c == '.' || c == '_' || c == '-'
  }

  predicate ValidServiceCheckName(name: string) {
    |name| > 0 &&
    forall i :: 0 <= i < |name| ==> ValidNameChar(name[i])
  }

  predicate ValidHostname(h: string) {
    |h| > 0 &&
    forall i :: 0 <= i < |h| ==> h[i] != '|' && h[i] != '\n' && h[i] != '\r' && h[i] != '\0'
  }

  predicate ValidMessage(m: string) {
    |m| > 0 &&
    forall i :: 0 <= i < |m| ==> m[i] != '|' && m[i] != '\n' && m[i] != '\r' && m[i] != '\0'
  }

  datatype ServiceCheckPacket = ServiceCheckPacket(
    name:      string,
    status:    ServiceCheckStatus,
    timestamp: Option<int>,
    hostname:  Option<string>,
    tags:      seq<string>,
    message:   Option<string>
  )

  predicate ValidServiceCheck(sc: ServiceCheckPacket) {
    ValidServiceCheckName(sc.name) &&
    (sc.timestamp.Some? ==> sc.timestamp.value >= 0) &&
    (sc.hostname.Some? ==> ValidHostname(sc.hostname.value)) &&
    Tags.ValidTags(sc.tags) &&
    (sc.message.Some? ==> ValidMessage(sc.message.value))
  }

  function TimestampSection(ts: Option<int>): string
    requires ts.Some? ==> ts.value >= 0
  {
    match ts {
      case None    => ""
      case Some(t) => "|d:" + IntToString(t)
    }
  }

  function HostnameSection(h: Option<string>): string
    requires h.Some? ==> ValidHostname(h.value)
  {
    match h {
      case None            => ""
      case Some(hostname)  => "|h:" + hostname
    }
  }

  function MessageSection(m: Option<string>): string
    requires m.Some? ==> ValidMessage(m.value)
  {
    match m {
      case None      => ""
      case Some(msg) => "|m:" + msg
    }
  }

  // Build the complete wire-format service check packet.
  function BuildServiceCheckPacket(sc: ServiceCheckPacket): string
    requires ValidServiceCheck(sc)
  {
    "_sc|" + sc.name + "|" + StatusDigit(sc.status) +
    TimestampSection(sc.timestamp) +
    HostnameSection(sc.hostname) +
    Tags.SerializeTags(sc.tags) +
    MessageSection(sc.message)
  }

  // --- Structural lemmas ---

  // Packet always starts with the service check prefix.
  lemma PacketStartsWithSc(sc: ServiceCheckPacket)
    requires ValidServiceCheck(sc)
    ensures |BuildServiceCheckPacket(sc)| >= 4
    ensures BuildServiceCheckPacket(sc)[..4] == "_sc|"
  {}

  // The name field appears immediately after the prefix.
  lemma PacketNameAtCorrectPosition(sc: ServiceCheckPacket)
    requires ValidServiceCheck(sc)
    ensures BuildServiceCheckPacket(sc)[4..4 + |sc.name|] == sc.name
  {}

  // A pipe separates name from status.
  lemma PacketPipeAfterName(sc: ServiceCheckPacket)
    requires ValidServiceCheck(sc)
    ensures |BuildServiceCheckPacket(sc)| > 4 + |sc.name|
    ensures BuildServiceCheckPacket(sc)[4 + |sc.name|] == '|'
  {}

  // The status digit occupies exactly one character after the pipe.
  lemma PacketStatusDigitCorrect(sc: ServiceCheckPacket)
    requires ValidServiceCheck(sc)
    ensures BuildServiceCheckPacket(sc)[4 + |sc.name| + 1 .. 4 + |sc.name| + 2] == StatusDigit(sc.status)
  {
    StatusDigitIsOne(sc.status);
  }

  // With no optional fields the packet is the minimal form.
  lemma MinimalPacket(sc: ServiceCheckPacket)
    requires ValidServiceCheck(sc)
    requires sc.timestamp.None?
    requires sc.hostname.None?
    requires |sc.tags| == 0
    requires sc.message.None?
    ensures BuildServiceCheckPacket(sc) == "_sc|" + sc.name + "|" + StatusDigit(sc.status)
  {}

  // When a timestamp is present, "|d:" follows the status digit.
  lemma TimestampSectionCorrect(sc: ServiceCheckPacket)
    requires ValidServiceCheck(sc)
    requires sc.timestamp.Some?
    ensures BuildServiceCheckPacket(sc)[4 + |sc.name| + 2] == '|'
    ensures BuildServiceCheckPacket(sc)[4 + |sc.name| + 3] == 'd'
    ensures BuildServiceCheckPacket(sc)[4 + |sc.name| + 4] == ':'
  {
    StatusDigitIsOne(sc.status);
  }

  // When no timestamp but hostname present, "|h:" follows the status digit.
  lemma HostnameSectionCorrect(sc: ServiceCheckPacket)
    requires ValidServiceCheck(sc)
    requires sc.timestamp.None?
    requires sc.hostname.Some?
    ensures BuildServiceCheckPacket(sc)[4 + |sc.name| + 2] == '|'
    ensures BuildServiceCheckPacket(sc)[4 + |sc.name| + 3] == 'h'
    ensures BuildServiceCheckPacket(sc)[4 + |sc.name| + 4] == ':'
  {
    StatusDigitIsOne(sc.status);
  }

  // When no timestamp, no hostname, but tags present, "|#" follows the status digit.
  lemma TagsSectionCorrect(sc: ServiceCheckPacket)
    requires ValidServiceCheck(sc)
    requires sc.timestamp.None?
    requires sc.hostname.None?
    requires |sc.tags| > 0
    ensures BuildServiceCheckPacket(sc)[4 + |sc.name| + 2] == '|'
    ensures BuildServiceCheckPacket(sc)[4 + |sc.name| + 3] == '#'
  {
    StatusDigitIsOne(sc.status);
    Tags.SerializeTagsNonEmptyStartsWithPipeHash(sc.tags);
  }

  // When only a message is present, "|m:" follows the status digit.
  lemma MessageSectionCorrect(sc: ServiceCheckPacket)
    requires ValidServiceCheck(sc)
    requires sc.timestamp.None?
    requires sc.hostname.None?
    requires |sc.tags| == 0
    requires sc.message.Some?
    ensures BuildServiceCheckPacket(sc)[4 + |sc.name| + 2] == '|'
    ensures BuildServiceCheckPacket(sc)[4 + |sc.name| + 3] == 'm'
    ensures BuildServiceCheckPacket(sc)[4 + |sc.name| + 4] == ':'
  {
    StatusDigitIsOne(sc.status);
  }
}
