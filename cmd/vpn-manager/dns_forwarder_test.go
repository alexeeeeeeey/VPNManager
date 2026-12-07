package main

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/stretchr/testify/require"
)

func TestDNSMasqConfigIgnoresTemporaryFiles(t *testing.T) {
	dir := t.TempDir()
	temp := filepath.Join(dir, "dnsmasq.conf.cfg01411c.19040")
	require.NoError(t, os.WriteFile(temp, nil, 0600))
	_, err := dnsmasqConfig(dir)
	require.ErrorIs(t, err, os.ErrNotExist)

	config := filepath.Join(dir, "dnsmasq.conf.cfg01411c")
	require.NoError(t, os.WriteFile(config, nil, 0600))
	found, err := dnsmasqConfig(dir)
	require.NoError(t, err)
	require.Equal(t, config, found)

	require.NoError(t, os.WriteFile(filepath.Join(dir, "dnsmasq.conf.guest"), nil, 0600))
	_, err = dnsmasqConfig(dir)
	require.ErrorContains(t, err, "один экземпляр dnsmasq")
}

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
