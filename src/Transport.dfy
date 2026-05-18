// Transport.dfy — abstract UDP send interface for DogStatsD.
//
// Synchronous vs async: DogStatsD uses synchronous fire-and-forget UDP.
// Send blocks until the OS socket buffer accepts the datagram, then returns
// without waiting for delivery confirmation. Packets may be silently dropped;
// the protocol treats loss as acceptable. Synchronous send keeps the spec and
// every client implementation simple — no callbacks, futures, or retry loops.
include "Packet.dfy"

module Transport {
  import Packet
  import Metric
  import Tags

  // 8192 bytes: the Datadog Agent's per-datagram limit.
  // True UDP ceiling is 65507 bytes, but the agent processes packets in 8 KB
  // chunks. Staying at or below 8192 avoids silent agent-side truncation.
  const MAX_PACKET_SIZE: nat := 8192

  // Packet fits within the agent-imposed UDP datagram limit.
  predicate PacketFitsInUDP(p: string) {
    |p| <= MAX_PACKET_SIZE
  }

  // Bridge: connects Packet.BuildPacket output to PacketFitsInUDP.
  // Requires field-level component sizes so callers can prove the bound
  // from envelope properties without already knowing the total packet length.
  // BuildPacket concatenates: name + ":" + value + "|" + TypeSuffix +
  //   SampleRateSection + SerializeTags; the +2 accounts for the two
  //   literal separator characters.
  lemma BuildPacketFitsInUDP(e: Packet.Envelope)
    requires Packet.ValidEnvelope(e)
    requires |e.name| + 1 + |e.value| + 1 + |Metric.TypeSuffix(e.metricType)|
             + |Packet.SampleRateSection(e.sampleRate)|
             + |Tags.SerializeTags(e.tags)| <= MAX_PACKET_SIZE
    ensures PacketFitsInUDP(Packet.BuildPacket(e))
    ensures |Packet.BuildPacket(e)| > 0
  {
    Packet.PacketNonEmpty(e);
  }

  // Abstract transport with proven connection lifecycle.
  // Ghost field `isOpen` drives all pre/postconditions.
  // Concrete subclasses supply the extern UDP-socket body for Send.
  trait {:termination false} ITransport {
    ghost var isOpen: bool

    // Open the socket. Requires: not already open.
    method Open()
      requires !isOpen
      modifies this
      ensures  isOpen

    // Send one DogStatsD datagram. Synchronous fire-and-forget.
    // Requires: socket open, packet non-empty, within agent limit.
    // Guarantees: socket remains open after the call.
    method Send(packet: string)
      requires isOpen
      requires |packet| > 0
      requires PacketFitsInUDP(packet)
      modifies this
      ensures  isOpen

    // Close the socket. Requires: currently open.
    method Close()
      requires isOpen
      modifies this
      ensures  !isOpen
  }

  // UDPTransport: concrete UDP-socket implementation.
  // Bodies are provided by shim/TransportExtern.go; {:axiom} trusts postconditions.
  // Configuration: reads DOGSTATSD_HOST (default "127.0.0.1") and
  //   DOGSTATSD_PORT (default "8125") environment variables at Open() time.
  class {:extern "Transport", "UDPTransport"} UDPTransport extends ITransport {
    constructor {:extern} {:axiom} ()
      ensures !isOpen

    method {:extern} {:axiom} Open()
      requires !isOpen
      modifies this
      ensures  isOpen

    method {:extern} {:axiom} Send(packet: string)
      requires isOpen
      requires |packet| > 0
      requires PacketFitsInUDP(packet)
      modifies this
      ensures  isOpen

    method {:extern} {:axiom} Close()
      requires isOpen
      modifies this
      ensures  !isOpen
  }

  // ModelTransport proves the lifecycle contracts are satisfiable.
  // All three methods satisfy their pre/postconditions by construction.
  class ModelTransport extends ITransport {
    constructor()
      ensures !isOpen
    {
      isOpen := false;
    }

    method Open()
      requires !isOpen
      modifies this
      ensures  isOpen
    {
      isOpen := true;
    }

    // Body is a ghost no-op: the extern implementation delivers the bytes;
    // the model proves the postcondition `isOpen` holds trivially.
    method Send(packet: string)
      requires isOpen
      requires |packet| > 0
      requires PacketFitsInUDP(packet)
      modifies this
      ensures  isOpen
    {
      // isOpen unchanged; OS is responsible for datagram delivery.
    }

    method Close()
      requires isOpen
      modifies this
      ensures  !isOpen
    {
      isOpen := false;
    }
  }
}
