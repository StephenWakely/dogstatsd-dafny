// Core metric types and validity predicates for the DogStatsD protocol.
module Metric {

  datatype MetricType =
    | Counter
    | Gauge
    | Timer
    | Histogram
    | Set
    | Distribution

  // Characters permitted in a DogStatsD metric name.
  predicate ValidNameChar(c: char) {
    ('a' <= c <= 'z') || ('A' <= c <= 'Z') || ('0' <= c <= '9') ||
    c == '.' || c == '_' || c == '-'
  }

  predicate ValidMetricName(name: string) {
    |name| > 0 &&
    forall i :: 0 <= i < |name| ==> ValidNameChar(name[i])
  }

  predicate ValidSampleRate(r: real) {
    0.0 < r <= 1.0
  }

  function TypeSuffix(t: MetricType): string {
    match t {
      case Counter      => "c"
      case Gauge        => "g"
      case Timer        => "ms"
      case Histogram    => "h"
      case Set          => "s"
      case Distribution => "d"
    }
  }

  lemma TypeSuffixNonEmpty(t: MetricType)
    ensures |TypeSuffix(t)| > 0
  {}

  // A value string must be non-empty and must not contain '|' or ':',
  // which are wire-format delimiters.
  predicate ValidValue(v: string) {
    |v| > 0 && forall i :: 0 <= i < |v| ==> v[i] != '|' && v[i] != ':'
  }

  // Concatenation of two valid metric name strings is a valid metric name.
  lemma ValidMetricNameConcat(a: string, b: string)
    requires |a| == 0 || ValidMetricName(a)
    requires ValidMetricName(b)
    ensures ValidMetricName(a + b)
  {
    forall i | 0 <= i < |a + b| ensures ValidNameChar((a + b)[i]) {
      if i < |a| {
        assert (a + b)[i] == a[i];
      } else {
        assert (a + b)[i] == b[i - |a|];
      }
    }
  }

  // Set values are raw user strings; must exclude wire-format delimiters.
  predicate ValidSetValue(v: string) {
    |v| > 0 &&
    forall i :: 0 <= i < |v| ==> v[i] != '|' && v[i] != ':'
  }

  lemma ValidSetValueImpliesValidValue(v: string)
    requires ValidSetValue(v)
    ensures ValidValue(v)
  {}
}
