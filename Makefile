DAFNY    := dafny
GO       := go
GO_OUT   := src/Packet-go
GO_PKG   := $(GO_OUT)/src/Packet
GOPATH_  := $(abspath $(GO_OUT))

.PHONY: verify build test clean

# Verify Dafny proofs only (no compilation).
verify:
	$(DAFNY) verify dfyconfig.toml

# Full build: translate Dafny → Go, inject extern shim, compile.
# dafny build regenerates Packet.go but leaves PacketExterns.go in place.
build:
	cp shim/PacketExterns.go $(GO_PKG)/PacketExterns.go
	$(DAFNY) build --target go src/Packet.dfy

# Run extern unit tests (requires a prior `build` or `dafny translate`).
test: build
	cp shim/PacketExterns_test.go $(GO_PKG)/PacketExterns_test.go
	GO111MODULE=off GOPATH=$(GOPATH_) $(GO) test Packet -v

clean:
	rm -rf $(GO_OUT)
