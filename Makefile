DAFNY         := dafny
GO            := go
GO_BASE       := src/out
GO_OUT        := $(GO_BASE)-go
GO_PKG        := $(GO_OUT)/src/Packet
GO_TRANSPORT  := $(GO_OUT)/src/Transport
GOPATH_       := $(abspath $(GO_OUT))
DAFNY_RUNTIME := $(shell dirname $(shell which dafny))/../lib/Dafny/DafnyRuntimeGo

.PHONY: verify build test smoke clean

# Verify Dafny proofs only (no compilation).
verify:
	$(DAFNY) verify dfyconfig.toml

# Full build: translate Dafny → Go, inject runtime + extern shims, compile.
# Transport.dfy imports Packet.dfy, so a single translate emits all packages.
# The Dafny Go runtime (dafny + System_) is copied from the Dafny installation
# since `translate` (unlike `build`) does not bundle it automatically.
build:
	$(DAFNY) translate go --output $(GO_BASE) src/Transport.dfy
	-chmod -R u+w $(GO_OUT)/src/dafny $(GO_OUT)/src/System_
	rm -rf $(GO_OUT)/src/dafny $(GO_OUT)/src/System_
	cp -r $(DAFNY_RUNTIME)/dafny    $(GO_OUT)/src/
	cp -r $(DAFNY_RUNTIME)/System_  $(GO_OUT)/src/
	chmod -R u+w $(GO_OUT)/src/dafny $(GO_OUT)/src/System_
	cp shim/PacketExterns.go            $(GO_PKG)/PacketExterns.go
	cp shim/transport/TransportExtern.go $(GO_TRANSPORT)/TransportExtern.go
	GO111MODULE=off GOPATH=$(GOPATH_) $(GO) build Transport

# Run extern unit tests (requires a prior build).
test: build
	cp shim/PacketExterns_test.go $(GO_PKG)/PacketExterns_test.go
	GO111MODULE=off GOPATH=$(GOPATH_) $(GO) test Packet -v
	cp shim/transport/TransportExtern_test.go $(GO_TRANSPORT)/TransportExtern_test.go
	GO111MODULE=off GOPATH=$(GOPATH_) $(GO) test Transport -v

# Send a test metric to a local DogStatsD agent on localhost:8125.
# Requires a running agent; use DOGSTATSD_HOST/DOGSTATSD_PORT to override.
smoke: build
	GO111MODULE=off GOPATH=$(GOPATH_) $(GO) run cmd/smoke/main.go

clean:
	rm -rf $(GO_OUT)
