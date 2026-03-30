package main

import (
	"context"
	"fmt"
	"io"
	"log/slog"
	"math/rand"
	"net/http"
	"os"
	"os/signal"
	"strconv"
	"syscall"
	"time"

	otelinit "github.com/ensemble-observability/otel-init"
	"go.opentelemetry.io/otel/attribute"
	"go.opentelemetry.io/otel/codes"
	"go.opentelemetry.io/otel/trace"
)

var (
	tracer     trace.Tracer
	errorRate  float64
	latencyMS  int
	gatewayURL string
)

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	shutdown, err := otelinit.Init(ctx)
	if err != nil {
		slog.Error("otel init failed", "error", err)
		os.Exit(1)
	}
	defer shutdown.Shutdown(ctx)

	tracer = otelinit.Tracer("frontend")

	errorRate = envFloat("ERROR_RATE", 0.0)
	latencyMS = envInt("LATENCY_MS", 0)
	gatewayURL = envStr("API_GATEWAY_URL", "http://api-gateway:8081")

	mux := http.NewServeMux()
	mux.HandleFunc("/", handleIndex)
	mux.HandleFunc("/products", handleProducts)
	mux.HandleFunc("/cart", handleCart)
	mux.HandleFunc("/healthz", handleHealthz)
	mux.Handle("/metrics", otelinit.MetricsHandler())

	srv := &http.Server{Addr: ":8080", Handler: mux}

	go func() {
		slog.Info("frontend starting", "port", 8080, "error_rate", errorRate, "latency_ms", latencyMS)
		if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			slog.Error("server error", "error", err)
			os.Exit(1)
		}
	}()

	<-ctx.Done()
	slog.Info("shutting down frontend")

	shutCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	srv.Shutdown(shutCtx)
}

// handleIndex serves the root page and proxies to the API gateway.
func handleIndex(w http.ResponseWriter, r *http.Request) {
	ctx, span := tracer.Start(r.Context(), "GET /",
		trace.WithAttributes(attribute.String("http.method", r.Method), attribute.String("http.target", "/")))
	defer span.End()

	slog.Info("request", "method", r.Method, "path", "/", "trace_id", span.SpanContext().TraceID())

	if maybeInjectFault(ctx, w, span) {
		return
	}

	// Proxy to gateway root
	proxyToGateway(ctx, w, r, "/api/v1/")
}

// handleProducts proxies product listing requests to the API gateway.
func handleProducts(w http.ResponseWriter, r *http.Request) {
	ctx, span := tracer.Start(r.Context(), "GET /products",
		trace.WithAttributes(attribute.String("http.method", r.Method), attribute.String("http.target", "/products")))
	defer span.End()

	slog.Info("request", "method", r.Method, "path", "/products", "trace_id", span.SpanContext().TraceID())

	if maybeInjectFault(ctx, w, span) {
		return
	}

	proxyToGateway(ctx, w, r, "/api/v1/products")
}

// handleCart proxies cart requests to the API gateway.
func handleCart(w http.ResponseWriter, r *http.Request) {
	ctx, span := tracer.Start(r.Context(), "GET /cart",
		trace.WithAttributes(attribute.String("http.method", r.Method), attribute.String("http.target", "/cart")))
	defer span.End()

	slog.Info("request", "method", r.Method, "path", "/cart", "trace_id", span.SpanContext().TraceID())

	if maybeInjectFault(ctx, w, span) {
		return
	}

	proxyToGateway(ctx, w, r, "/api/v1/cart")
}

// handleHealthz returns 200 OK for Kubernetes liveness/readiness probes.
func handleHealthz(w http.ResponseWriter, r *http.Request) {
	w.WriteHeader(http.StatusOK)
	w.Write([]byte("ok"))
}

// maybeInjectFault injects configurable errors and latency for demo scenarios.
// Returns true if a fault was injected (caller should return early).
func maybeInjectFault(ctx context.Context, w http.ResponseWriter, span trace.Span) bool {
	if latencyMS > 0 {
		time.Sleep(time.Duration(latencyMS) * time.Millisecond)
		span.SetAttributes(attribute.Int("injected_latency_ms", latencyMS))
	}

	if errorRate > 0 && rand.Float64() < errorRate {
		span.SetStatus(codes.Error, "injected error")
		span.SetAttributes(attribute.Bool("error.injected", true))
		slog.Warn("injected error", "error_rate", errorRate)
		http.Error(w, `{"error":"internal server error (injected)"}`, http.StatusInternalServerError)
		return true
	}
	return false
}

// proxyToGateway forwards the request to the API gateway and streams the response back.
func proxyToGateway(ctx context.Context, w http.ResponseWriter, r *http.Request, path string) {
	_, span := tracer.Start(ctx, "proxy_to_gateway",
		trace.WithAttributes(attribute.String("gateway.url", gatewayURL+path)))
	defer span.End()

	req, err := http.NewRequestWithContext(ctx, r.Method, gatewayURL+path, r.Body)
	if err != nil {
		span.RecordError(err)
		span.SetStatus(codes.Error, err.Error())
		slog.Error("failed to create proxy request", "error", err)
		http.Error(w, `{"error":"proxy request creation failed"}`, http.StatusBadGateway)
		return
	}

	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		span.RecordError(err)
		span.SetStatus(codes.Error, err.Error())
		slog.Error("gateway request failed", "error", err, "url", gatewayURL+path)
		http.Error(w, `{"error":"gateway unavailable"}`, http.StatusBadGateway)
		return
	}
	defer resp.Body.Close()

	span.SetAttributes(attribute.Int("http.status_code", resp.StatusCode))

	w.Header().Set("Content-Type", resp.Header.Get("Content-Type"))
	w.WriteHeader(resp.StatusCode)
	io.Copy(w, resp.Body)
}

// --- env helpers ---

func envStr(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

func envFloat(key string, fallback float64) float64 {
	v := os.Getenv(key)
	if v == "" {
		return fallback
	}
	f, err := strconv.ParseFloat(v, 64)
	if err != nil {
		slog.Warn(fmt.Sprintf("invalid %s value, using default", key), "value", v, "default", fallback)
		return fallback
	}
	return f
}

func envInt(key string, fallback int) int {
	v := os.Getenv(key)
	if v == "" {
		return fallback
	}
	i, err := strconv.Atoi(v)
	if err != nil {
		slog.Warn(fmt.Sprintf("invalid %s value, using default", key), "value", v, "default", fallback)
		return fallback
	}
	return i
}
