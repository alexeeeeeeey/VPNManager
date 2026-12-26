package engine

import (
	"io"
	"net/http"
	"net/http/httptest"
	"sync/atomic"
	"testing"

	"github.com/alexeeeeeeey/OpenWrt-Xray-TProxy-Setup/internal/api"
	"github.com/stretchr/testify/require"
)

func TestProfilePing(t *testing.T) {
	for _, tc := range []struct {
		mode     api.ProbeRequestMode
		requests int32
	}{
		{api.Warm, 2},
		{api.Cold, 1},
	} {
		t.Run(string(tc.mode), func(t *testing.T) {
			var requests atomic.Int32
			server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				requests.Add(1)
				_, _ = io.WriteString(w, "ok")
			}))
			defer server.Close()
			r := New(Options{HealthURL: server.URL})
			_, err := r.measureLatency(t.Context(), server.Client(), tc.mode)
			require.NoError(t, err)
			require.Equal(t, tc.requests, requests.Load())
		})
	}
}

func TestWarmPingRejectsNewConnection(t *testing.T) {
	server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Connection", "close")
		w.WriteHeader(http.StatusNoContent)
	}))
	defer server.Close()
	r := New(Options{HealthURL: server.URL})
	_, err := r.measureLatency(t.Context(), server.Client(), api.Warm)
	require.ErrorContains(t, err, "соединение после прогрева закрыто")
}

func TestWarmPingRequiresSuccessfulSecondResponse(t *testing.T) {
	var requests atomic.Int32
	server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if requests.Add(1) == 1 {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		w.WriteHeader(http.StatusBadGateway)
	}))
	defer server.Close()
	r := New(Options{HealthURL: server.URL})
	_, err := r.measureLatency(t.Context(), server.Client(), api.Warm)
	require.ErrorContains(t, err, "нет ответа через профиль")
}
