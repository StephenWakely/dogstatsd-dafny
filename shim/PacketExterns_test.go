package Packet

import (
	"strings"
	"testing"

	_dafny "dafny"
)

// forbidden chars per the Dafny contract in Packet.dfy
var forbidden = []rune{'|', ':', ',', '#'}

func seqToString(seq _dafny.Sequence) string {
	return _dafny.SequenceVerbatimString(seq, false)
}

func assertNoForbiddenChars(t *testing.T, label, s string) {
	t.Helper()
	if len(s) == 0 {
		t.Errorf("%s: empty string", label)
	}
	for _, c := range forbidden {
		if strings.ContainsRune(s, c) {
			t.Errorf("%s: result %q contains forbidden char %q", label, s, c)
		}
	}
}

func TestRealToStringForbiddenChars(t *testing.T) {
	cases := []struct {
		label string
		val   _dafny.Real
	}{
		{"zero", _dafny.RealOf(0.0)},
		{"one", _dafny.RealOf(1.0)},
		{"negative", _dafny.RealOf(-1.5)},
		{"fractional", _dafny.RealOf(99.999)},
		{"small", _dafny.RealOfFrac(_dafny.IntOf(1), _dafny.IntOf(100))},
		{"large", _dafny.RealOf(1e9)},
		{"negative_frac", _dafny.RealOf(-0.01)},
		{"one_third", _dafny.RealOfFrac(_dafny.IntOf(1), _dafny.IntOf(3))},
		{"two_thirds", _dafny.RealOfFrac(_dafny.IntOf(2), _dafny.IntOf(3))},
	}
	c := Companion_Default___
	for _, tc := range cases {
		t.Run(tc.label, func(t *testing.T) {
			s := seqToString(c.RealToString(tc.val))
			t.Logf("RealToString(%s) = %q", tc.label, s)
			assertNoForbiddenChars(t, "RealToString/"+tc.label, s)
		})
	}
}

func TestIntToStringForbiddenChars(t *testing.T) {
	cases := []struct {
		label string
		val   _dafny.Int
	}{
		{"zero", _dafny.IntOf(0)},
		{"positive", _dafny.IntOf(42)},
		{"negative", _dafny.IntOf(-7)},
		{"large", _dafny.IntOfString("9999999999999999999")},
	}
	c := Companion_Default___
	for _, tc := range cases {
		t.Run(tc.label, func(t *testing.T) {
			s := seqToString(c.IntToString(tc.val))
			t.Logf("IntToString(%s) = %q", tc.label, s)
			assertNoForbiddenChars(t, "IntToString/"+tc.label, s)
		})
	}
}
