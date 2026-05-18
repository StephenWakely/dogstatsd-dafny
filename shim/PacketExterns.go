// Package Packet — Go extern implementations for {:extern} functions in Packet.dfy.
//
// Place this file in the generated Dafny Go output directory alongside Packet.go
// before running `go build`. See the Makefile target `build-go` for the full workflow.
package Packet

import _dafny "dafny"

// RealToString serializes a Dafny real as a decimal string.
// Output contains only digits, '.', and an optional leading '-'.
// Satisfies the Dafny contract: non-empty, no '|', ':', ',', or '#'.
func (_static *CompanionStruct_Default___) RealToString(r _dafny.Real) _dafny.Sequence {
	return _dafny.UnicodeSeqOfUtf8Bytes(r.String())
}

// IntToString serializes a Dafny integer as a decimal string.
// Output contains only digits and an optional leading '-'.
// Satisfies the Dafny contract: non-empty, no '|', ':', ',', or '#'.
func (_static *CompanionStruct_Default___) IntToString(n _dafny.Int) _dafny.Sequence {
	return _dafny.UnicodeSeqOfUtf8Bytes(n.String())
}
