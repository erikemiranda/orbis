//go:build windows

package winlocal

import (
	"bytes"
	"testing"
)

func TestDPAPIRoundTrip(t *testing.T) {
	fixture := []byte("0000sample-private-code-for-test")
	encrypted, e := protectData(fixture, false)
	if e != nil {
		t.Fatal(e)
	}
	if bytes.Contains(encrypted, fixture) {
		t.Fatal("plaintext in output")
	}
	decrypted, e := protectData(encrypted, true)
	if e != nil || !bytes.Equal(decrypted, fixture) {
		t.Fatal("DPAPI round trip failed")
	}
}
