// Smoke test: send one metric to a local DogStatsD agent via UDPTransport.
//
// Usage:
//
//	go run cmd/smoke/main.go                        # targets localhost:8125
//	DOGSTATSD_HOST=1.2.3.4 DOGSTATSD_PORT=9125 go run cmd/smoke/main.go
//
// Build the Dafny Go output first with `make build`, then run from the repo root:
//
//	GO111MODULE=off GOPATH=$(pwd)/src/Packet-go go run cmd/smoke/main.go
package main

import (
	"fmt"
	"os"

	Transport "Transport"
	_dafny "dafny"
)

func main() {
	host := os.Getenv("DOGSTATSD_HOST")
	if host == "" {
		host = "127.0.0.1"
	}
	port := os.Getenv("DOGSTATSD_PORT")
	if port == "" {
		port = "8125"
	}
	fmt.Printf("Sending test metric to %s:%s ...\n", host, port)

	t := Transport.New_UDPTransport_()
	t.Open()
	defer t.Close()

	metric := "dogstatsd.dafny.smoke:1|c|#test:true"
	t.Send(_dafny.UnicodeSeqOfUtf8Bytes(metric))

	fmt.Printf("Sent: %s\n", metric)
}
