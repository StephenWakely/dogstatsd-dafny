DAFNY         := dafny
GO            := go
GO_OUT        := src/Packet-go
GO_PKG        := $(GO_OUT)/src/Packet
GO_TRANSPORT  := $(GO_OUT)/src/Transport
GOPATH_       := $(abspath $(GO_OUT))

.PHONY: verify build test smoke clean

# Verify Dafny proofs only (no compilation).
verify:
	$(DAFNY) verify dfyconfig.toml

# Full build: translate Dafny → Go, inject extern shims, compile.
# dafny build regenerates .go files but leaves *Extern.go shims in place.
build:
	cp shim/PacketExterns.go $(GO_PKG)/PacketExterns.go
	$(DAFNY) build --target go src/Packet.dfy
	mkdir -p $(GO_TRANSPORT)
	cp shim/transport/TransportExtern.go $(GO_TRANSPORT)/TransportExtern.go
	$(DAFNY) build --target go src/Transport.dfy

# Run extern unit tests (requires a prior `build` or `dafny translate`).
test: build
	cp shim/PacketExterns_test.go $(GO_PKG)/PacketExterns_test.go
	GO111MODULE=off GOPATH=$(GOPATH_) $(GO) test Packet -v

# Send a test metric to a local DogStatsD agent on localhost:8125.
# Requires a running agent; use DOGSTATSD_HOST/DOGSTATSD_PORT to override.
smoke: build
	GO111MODULE=off GOPATH=$(GOPATH_) $(GO) run cmd/smoke/main.go

clean:
	rm -rf $(GO_OUT)
