// Tag validation and serialization.
// DogStatsD tags: comma-separated key[:value] pairs, no pipe/hash/newline chars.
module Tags {

  predicate ValidTagChar(c: char) {
    c != ',' && c != '|' && c != '#' && c != '\n' && c != '\r' && c != '\0'
  }

  // Tag structural validation policy (decision record)
  // ====================================================
  // DogStatsD accepts two tag forms:
  //   key:value  — e.g. "env:prod", "region:us-east-1"
  //   standalone — e.g. "production", "canary"
  // Requiring exactly one colon would reject all standalone tags, which are
  // legal per the DogStatsD wire protocol.  We therefore validate only at the
  // character level: non-empty, no reserved chars (comma, pipe, hash,
  // newline, null).  The key:value structure is a Datadog convention enforced
  // by the emitting application, not by this layer.
  // Note: multiple colons are also permitted (e.g. "region:us:east-1"); the
  // protocol does not constrain colon count.
  predicate ValidTag(tag: string) {
    |tag| > 0 &&
    forall i :: 0 <= i < |tag| ==> ValidTagChar(tag[i])
  }

  predicate ValidTags(tags: seq<string>) {
    forall i :: 0 <= i < |tags| ==> ValidTag(tags[i])
  }

  lemma ValidTagsConcat(a: seq<string>, b: seq<string>)
    requires ValidTags(a)
    requires ValidTags(b)
    ensures ValidTags(a + b)
  {}

  // Comma-join a non-empty, validated tag sequence.
  function JoinTags(tags: seq<string>): string
    requires |tags| > 0
    requires ValidTags(tags)
    decreases |tags|
  {
    if |tags| == 1 then tags[0]
    else tags[0] + "," + JoinTags(tags[1..])
  }

  lemma JoinTagsNonEmpty(tags: seq<string>)
    requires |tags| > 0
    requires ValidTags(tags)
    ensures |JoinTags(tags)| > 0
    decreases |tags|
  {
    if |tags| > 1 {
      assert |tags[0]| > 0;
    }
  }

  // Returns "" when no tags; "|#tag1,tag2,..." otherwise.
  function SerializeTags(tags: seq<string>): string
    requires ValidTags(tags)
  {
    if |tags| == 0 then ""
    else "|#" + JoinTags(tags)
  }

  lemma SerializeTagsEmpty(tags: seq<string>)
    requires ValidTags(tags)
    requires |tags| == 0
    ensures SerializeTags(tags) == ""
  {}

  lemma SerializeTagsNonEmptyStartsWithPipeHash(tags: seq<string>)
    requires ValidTags(tags)
    requires |tags| > 0
    ensures |SerializeTags(tags)| >= 2
    ensures SerializeTags(tags)[0] == '|'
    ensures SerializeTags(tags)[1] == '#'
  {
    JoinTagsNonEmpty(tags);
  }
}
