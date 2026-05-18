// Package Packet — Go extern implementations for {:extern} functions in Packet.dfy.
//
// Place this file in the generated Dafny Go output directory alongside Packet.go
// before running `go build`. See the Makefile target `build-go` for the full workflow.
package Packet

import (
	"math/big"
	"strings"

	_dafny "dafny"
)

// RealToString serializes a Dafny real as a decimal string.
// Output contains only digits, '.', and an optional leading '-'.
// Satisfies the Dafny contract: non-empty, no '|', ':', ',', or '#'.
//
// _dafny.Real.String() returns "(N.0 / D.0)" when the denominator is not of
// the form 2^a * 5^b (non-terminating decimal). In that case we fall back to
// big.Rat.FloatString(17) for a 17-digit decimal approximation.
func (_static *CompanionStruct_Default___) RealToString(r _dafny.Real) _dafny.Sequence {
	s := r.String()
	if strings.HasPrefix(s, "(") {
		num := new(big.Int)
		denom := new(big.Int)
		num.SetString(r.Num().String(), 10)
		denom.SetString(r.Denom().String(), 10)
		s = new(big.Rat).SetFrac(num, denom).FloatString(17)
	}
	return _dafny.UnicodeSeqOfUtf8Bytes(s)
}

// IntToString serializes a Dafny integer as a decimal string.
// Output contains only digits and an optional leading '-'.
// Satisfies the Dafny contract: non-empty, no '|', ':', ',', or '#'.
func (_static *CompanionStruct_Default___) IntToString(n _dafny.Int) _dafny.Sequence {
	return _dafny.UnicodeSeqOfUtf8Bytes(n.String())
}
