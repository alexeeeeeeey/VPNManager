package main

import (
	"context"
	"errors"
	"os"
	"testing"
	"time"

	"github.com/stretchr/testify/require"
)

func TestWaitForDNSMasqRetriesMissingConfig(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	attempts := 0
	err := waitForDNSMasq(ctx, func() (string, error) {
		attempts++
		if attempts == 1 {
			return "", os.ErrNotExist
		}
		return "/tmp/dnsmasq.d/vpn-manager-dns.conf", nil
	})
	require.NoError(t, err)
	require.Equal(t, 2, attempts)
}

func TestWaitForDNSMasqStopsOnPermanentError(t *testing.T) {
	ambiguous := errors.New("multiple dnsmasq instances")
	err := waitForDNSMasq(context.Background(), func() (string, error) {
		return "", ambiguous
	})
	require.ErrorIs(t, err, ambiguous)
}
