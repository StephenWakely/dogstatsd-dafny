package Transport

import (
	"strings"
	"testing"

	_dafny "dafny"
)

// mustPanic asserts fn panics with a message containing want.
func mustPanic(t *testing.T, want string, fn func()) {
	t.Helper()
	defer func() {
		r := recover()
		if r == nil {
			t.Fatalf("expected panic containing %q, got none", want)
		}
		msg, ok := r.(string)
		if !ok || !strings.Contains(msg, want) {
			t.Fatalf("unexpected panic value: %v", r)
		}
	}()
	fn()
}

func openTransport(t *testing.T) *UDPTransport {
	t.Helper()
	t.Setenv("DOGSTATSD_HOST", "127.0.0.1")
	t.Setenv("DOGSTATSD_PORT", "9") // discard port; UDP DialUDP succeeds without a server
	tr := New_UDPTransport_()
	tr.Open()
	return tr
}

// TestOpenDoubleOpenPanics verifies the runtime guard added in bd04e2b:
// a second call to Open() must panic rather than silently leaking the first conn.
func TestOpenDoubleOpenPanics(t *testing.T) {
	tr := openTransport(t)
	defer tr.Close()

	mustPanic(t, "socket already open", func() {
		tr.Open()
	})
}

// TestCloseDoubleClosePanics verifies the symmetric guard on Close().
func TestCloseDoubleClosePanics(t *testing.T) {
	tr := openTransport(t)
	tr.Close()

	mustPanic(t, "socket already closed", func() {
		tr.Close()
	})
}

// TestOpenCloseLifecycle verifies clean open → close cycle leaves conn nil.
func TestOpenCloseLifecycle(t *testing.T) {
	tr := openTransport(t)
	tr.Close()
	if tr.conn != nil {
		t.Fatal("conn should be nil after Close")
	}
}

// TestSendPanicsWhenClosed verifies Send panics when socket is not open.
func TestSendPanicsWhenClosed(t *testing.T) {
	tr := New_UDPTransport_()
	mustPanic(t, "socket not open", func() {
		// Dafny compiles string to CodePoint sequences; use UnicodeSeqOfUtf8Bytes.
		tr.Send(_dafny.UnicodeSeqOfUtf8Bytes("test.metric:1|c"))
	})
}

// TestSendFireAndForget verifies Send succeeds on an open socket (port 9 = discard).
// UDP is connectionless; the write succeeds locally regardless of whether a server
// listens. No ACK expected — fire-and-forget contract.
func TestSendFireAndForget(t *testing.T) {
	tr := openTransport(t)
	defer tr.Close()
	// Must not panic.
	tr.Send(_dafny.UnicodeSeqOfUtf8Bytes("test.metric:1|c"))
}
