// Public API for the DogStatsD client.
// Methods here build verified Envelopes and delegate serialization to Packet.
include "Packet.dfy"
include "Strings.dfy"

module Client {
  import opened Metric
  import opened Packet
  import opened Strings
  import Tags

  datatype Config = Config(
    host:        string,
    port:        int,
    namespace:   string,   // prepended to every metric name, e.g. "myapp."
    defaultTags: seq<string>,
    sampleRate:  real
  )

  predicate ValidConfig(cfg: Config) {
    |cfg.host| > 0 &&
    0 < cfg.port < 65536 &&
    // Namespace must end with '.' when non-empty (e.g. "myapp.") so ns+name stays a valid metric name.
    (|cfg.namespace| == 0 || (ValidMetricName(cfg.namespace) && cfg.namespace[|cfg.namespace|-1] == '.')) &&
    Tags.ValidTags(cfg.defaultTags) &&
    ValidSampleRate(cfg.sampleRate)
  }

  // Merge default tags with call-site tags, preserving validity.
  function MergeTags(defaults: seq<string>, extra: seq<string>): seq<string>
    requires Tags.ValidTags(defaults)
    requires Tags.ValidTags(extra)
    ensures Tags.ValidTags(MergeTags(defaults, extra))
  {
    Tags.ValidTagsConcat(defaults, extra);
    defaults + extra
  }

  // Apply namespace prefix when configured.
  // ns must end with '.' (e.g. "myapp.") or be empty; this ensures ns+name is still a valid metric name.
  function ApplyNamespace(ns: string, name: string): string
    requires |name| > 0
    requires |ns| == 0 || (ValidMetricName(ns) && ns[|ns|-1] == '.')
    requires ValidMetricName(name)
    ensures ValidMetricName(ApplyNamespace(ns, name))
    ensures |ApplyNamespace(ns, name)| > 0
  {
    if |ns| == 0 then name
    else
      ValidMetricNameConcat(ns, name);
      ns + name
  }

  // --- Metric helpers ---

  // Build a validated counter Envelope.
  function CounterEnvelope(name: string, value: int,
                            tags: seq<string>, cfg: Config): Envelope
    requires ValidMetricName(name)
    requires Tags.ValidTags(tags)
    requires ValidConfig(cfg)
    ensures ValidEnvelope(CounterEnvelope(name, value, tags, cfg))
  {
    var fullName := ApplyNamespace(cfg.namespace, name);
    var merged   := MergeTags(cfg.defaultTags, tags);
    Envelope(
      name       := fullName,
      value      := IntToString(value),
      metricType := Counter,
      sampleRate := cfg.sampleRate,
      tags       := merged
    )
  }

  // Build a validated gauge Envelope.
  function GaugeEnvelope(name: string, value: real,
                          tags: seq<string>, cfg: Config): Envelope
    requires ValidMetricName(name)
    requires Tags.ValidTags(tags)
    requires ValidConfig(cfg)
    ensures ValidEnvelope(GaugeEnvelope(name, value, tags, cfg))
  {
    var fullName := ApplyNamespace(cfg.namespace, name);
    var merged   := MergeTags(cfg.defaultTags, tags);
    Envelope(
      name       := fullName,
      value      := RealToString(value),
      metricType := Gauge,
      sampleRate := cfg.sampleRate,
      tags       := merged
    )
  }

  // Serialize a counter to its wire-format packet string.
  // The packet is guaranteed non-empty by PacketNonEmpty.
  function CounterPacket(name: string, value: int,
                          tags: seq<string>, cfg: Config): string
    requires ValidMetricName(name)
    requires Tags.ValidTags(tags)
    requires ValidConfig(cfg)
    ensures |CounterPacket(name, value, tags, cfg)| > 0
  {
    var e := CounterEnvelope(name, value, tags, cfg);
    PacketNonEmpty(e);
    BuildPacket(e)
  }

  // Serialize a gauge to its wire-format packet string.
  function GaugePacket(name: string, value: real,
                        tags: seq<string>, cfg: Config): string
    requires ValidMetricName(name)
    requires Tags.ValidTags(tags)
    requires ValidConfig(cfg)
    ensures |GaugePacket(name, value, tags, cfg)| > 0
  {
    var e := GaugeEnvelope(name, value, tags, cfg);
    PacketNonEmpty(e);
    BuildPacket(e)
  }

  // Build a validated timer Envelope. Value is duration in milliseconds.
  function TimerEnvelope(name: string, value: real,
                          tags: seq<string>, cfg: Config): Envelope
    requires ValidMetricName(name)
    requires Tags.ValidTags(tags)
    requires ValidConfig(cfg)
    ensures ValidEnvelope(TimerEnvelope(name, value, tags, cfg))
  {
    var fullName := ApplyNamespace(cfg.namespace, name);
    var merged   := MergeTags(cfg.defaultTags, tags);
    Envelope(
      name       := fullName,
      value      := RealToString(value),
      metricType := Timer,
      sampleRate := cfg.sampleRate,
      tags       := merged
    )
  }

  // Serialize a timer to its wire-format packet string.
  function TimerPacket(name: string, value: real,
                        tags: seq<string>, cfg: Config): string
    requires ValidMetricName(name)
    requires Tags.ValidTags(tags)
    requires ValidConfig(cfg)
    ensures |TimerPacket(name, value, tags, cfg)| > 0
  {
    var e := TimerEnvelope(name, value, tags, cfg);
    PacketNonEmpty(e);
    BuildPacket(e)
  }

  // Build a validated histogram Envelope.
  function HistogramEnvelope(name: string, value: real,
                              tags: seq<string>, cfg: Config): Envelope
    requires ValidMetricName(name)
    requires Tags.ValidTags(tags)
    requires ValidConfig(cfg)
    ensures ValidEnvelope(HistogramEnvelope(name, value, tags, cfg))
  {
    var fullName := ApplyNamespace(cfg.namespace, name);
    var merged   := MergeTags(cfg.defaultTags, tags);
    Envelope(
      name       := fullName,
      value      := RealToString(value),
      metricType := Histogram,
      sampleRate := cfg.sampleRate,
      tags       := merged
    )
  }

  // Serialize a histogram to its wire-format packet string.
  function HistogramPacket(name: string, value: real,
                            tags: seq<string>, cfg: Config): string
    requires ValidMetricName(name)
    requires Tags.ValidTags(tags)
    requires ValidConfig(cfg)
    ensures |HistogramPacket(name, value, tags, cfg)| > 0
  {
    var e := HistogramEnvelope(name, value, tags, cfg);
    PacketNonEmpty(e);
    BuildPacket(e)
  }

  // Build a validated set Envelope. Value is an arbitrary string member.
  function SetEnvelope(name: string, value: string,
                       tags: seq<string>, cfg: Config): Envelope
    requires ValidMetricName(name)
    requires ValidSetValue(value)
    requires Tags.ValidTags(tags)
    requires ValidConfig(cfg)
    ensures ValidEnvelope(SetEnvelope(name, value, tags, cfg))
  {
    ValidSetValueImpliesValidValue(value);
    var fullName := ApplyNamespace(cfg.namespace, name);
    var merged   := MergeTags(cfg.defaultTags, tags);
    Envelope(
      name       := fullName,
      value      := value,
      metricType := Set,
      sampleRate := cfg.sampleRate,
      tags       := merged
    )
  }

  // Serialize a set to its wire-format packet string.
  function SetPacket(name: string, value: string,
                     tags: seq<string>, cfg: Config): string
    requires ValidMetricName(name)
    requires ValidSetValue(value)
    requires Tags.ValidTags(tags)
    requires ValidConfig(cfg)
    ensures |SetPacket(name, value, tags, cfg)| > 0
  {
    var e := SetEnvelope(name, value, tags, cfg);
    PacketNonEmpty(e);
    BuildPacket(e)
  }

  // Build a validated distribution Envelope.
  function DistributionEnvelope(name: string, value: real,
                                 tags: seq<string>, cfg: Config): Envelope
    requires ValidMetricName(name)
    requires Tags.ValidTags(tags)
    requires ValidConfig(cfg)
    ensures ValidEnvelope(DistributionEnvelope(name, value, tags, cfg))
  {
    var fullName := ApplyNamespace(cfg.namespace, name);
    var merged   := MergeTags(cfg.defaultTags, tags);
    Envelope(
      name       := fullName,
      value      := RealToString(value),
      metricType := Distribution,
      sampleRate := cfg.sampleRate,
      tags       := merged
    )
  }

  // Serialize a distribution to its wire-format packet string.
  function DistributionPacket(name: string, value: real,
                               tags: seq<string>, cfg: Config): string
    requires ValidMetricName(name)
    requires Tags.ValidTags(tags)
    requires ValidConfig(cfg)
    ensures |DistributionPacket(name, value, tags, cfg)| > 0
  {
    var e := DistributionEnvelope(name, value, tags, cfg);
    PacketNonEmpty(e);
    BuildPacket(e)
  }
}
