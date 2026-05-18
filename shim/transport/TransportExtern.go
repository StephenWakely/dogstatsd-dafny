// Package Transport — Go extern implementation of UDPTransport from Transport.dfy.
//
// Place this file in the generated Dafny Go output directory alongside Transport.go
// before running `go build`. See the Makefile target `build` for the full workflow.
//
// Configuration (read at Open() time):
//
//	DOGSTATSD_HOST  — agent hostname or IP  (default: 127.0.0.1)
//	DOGSTATSD_PORT  — agent UDP port        (default: 8125)
package Transport

import (
	"net"
	"os"

	_dafny "dafny"
)

// UDPTransport is the concrete UDP-socket implementation of ITransport.
// It satisfies the Dafny lifecycle contract:
//   - Open requires !isOpen; postcondition isOpen
//   - Send requires isOpen; postcondition isOpen (fire-and-forget, no ACK)
//   - Close requires isOpen; postcondition !isOpen
//
// Ghost field isOpen is erased by the Dafny compiler; the runtime analog
// is conn != nil (open) vs conn == nil (closed).
type UDPTransport struct {
	conn *net.UDPConn
}

// New_UDPTransport_ is the constructor called by Dafny-compiled code.
// Mirrors the {:extern} constructor in Transport.dfy.
func New_UDPTransport_() *UDPTransport {
	return &UDPTransport{}
}

// Open creates a connected UDP socket to the DogStatsD agent.
// Reads DOGSTATSD_HOST and DOGSTATSD_PORT from the environment.
func (t *UDPTransport) Open() {
	if t.conn != nil {
		panic("TransportExtern.Open: socket already open")
	}
	host := os.Getenv("DOGSTATSD_HOST")
	if host == "" {
		host = "127.0.0.1"
	}
	port := os.Getenv("DOGSTATSD_PORT")
	if port == "" {
		port = "8125"
	}
	addr, err := net.ResolveUDPAddr("udp", host+":"+port)
	if err != nil {
		panic("TransportExtern.Open: invalid address: " + err.Error())
	}
	conn, err := net.DialUDP("udp", nil, addr)
	if err != nil {
		panic("TransportExtern.Open: dial failed: " + err.Error())
	}
	t.conn = conn
}

// Send writes one DogStatsD datagram to the open socket.
// Synchronous fire-and-forget: blocks until the OS buffer accepts the
// datagram, then returns. Delivery is not confirmed; UDP loss is acceptable.
func (t *UDPTransport) Send(packet _dafny.Sequence) {
	if t.conn == nil {
		panic("TransportExtern.Send: socket not open")
	}
	// SequenceVerbatimString(seq, false) extracts UTF-8 content without quotes.
	raw := _dafny.SequenceVerbatimString(packet, false)
	_, err := t.conn.Write([]byte(raw))
	if err != nil {
		// DogStatsD treats packet loss as acceptable; swallow write errors.
		_ = err
	}
}

// Close shuts down the UDP socket.
func (t *UDPTransport) Close() {
	if t.conn == nil {
		panic("TransportExtern.Close: socket already closed")
	}
	_ = t.conn.Close()
	t.conn = nil
}
