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
	"strings"
	"syscall"
	"time"

	otelinit "github.com/ensemble-observability/otel-init"
	"go.opentelemetry.io/otel/attribute"
	"go.opentelemetry.io/otel/codes"
	"go.opentelemetry.io/otel/trace"
)

var (
	tracer          trace.Tracer
	errorRate       float64
	latencyMS       int
	productCatalogURL string
	cartCheckoutURL   string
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

	tracer = otelinit.Tracer("api-gateway")

	errorRate = envFloat("ERROR_RATE", 0.0)
	latencyMS = envInt("LATENCY_MS", 0)
	productCatalogURL = envStr("PRODUCT_CATALOG_URL", "http://product-catalog:8082")
	cartCheckoutURL = envStr("CART_CHECKOUT_URL", "http://cart-checkout:8083")

	mux := http.NewServeMux()
	mux.HandleFunc("/api/v1/products/", handleProductByID)
	mux.HandleFunc("/api/v1/products", handleProducts)
	mux.HandleFunc("/api/v1/cart", handleCart)
	mux.HandleFunc("/api/v1/checkout", handleCheckout)
	mux.HandleFunc("/api/v1/", handleAPIRoot)
	mux.HandleFunc("/healthz", handleHealthz)
	mux.Handle("/metrics", otelinit.MetricsHandler())

	srv := &http.Server{Addr: ":8081", Handler: mux}

	go func() {
		slog.Info("api-gateway starting", "port", 8081, "error_rate", errorRate, "latency_ms", latencyMS)
		if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			slog.Error("server error", "error", err)
			os.Exit(1)
		}
	}()

	<-ctx.Done()
	slog.Info("shutting down api-gateway")

	shutCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	srv.Shutdown(shutCtx)
}

// handleAPIRoot returns a JSON status response for the API root.
func handleAPIRoot(w http.ResponseWriter, r *http.Request) {
	_, span := tracer.Start(r.Context(), "GET /api/v1/",
		trace.WithAttributes(attribute.String("http.method", r.Method), attribute.String("http.target", "/api/v1/")))
	defer span.End()

	slog.Info("request", "method", r.Method, "path", "/api/v1/", "trace_id", span.SpanContext().TraceID())

	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusOK)
	w.Write([]byte(`{"service":"api-gateway","status":"ok","version":"v1"}`))
}

// handleProducts proxies product listing requests to the product catalog service.
func handleProducts(w http.ResponseWriter, r *http.Request) {
	ctx, span := tracer.Start(r.Context(), "GET /api/v1/products",
		trace.WithAttributes(attribute.String("http.method", r.Method), attribute.String("http.target", "/api/v1/products")))
	defer span.End()

	slog.Info("request", "method", r.Method, "path", "/api/v1/products", "trace_id", span.SpanContext().TraceID())

	if maybeInjectFault(ctx, w, span) {
		return
	}

	proxyRequest(ctx, w, r, productCatalogURL+"/products")
}

// handleProductByID proxies individual product requests to the product catalog service.
func handleProductByID(w http.ResponseWriter, r *http.Request) {
	// Extract product ID from path: /api/v1/products/{id}
	id := strings.TrimPrefix(r.URL.Path, "/api/v1/products/")

	ctx, span := tracer.Start(r.Context(), "GET /api/v1/products/{id}",
		trace.WithAttributes(
			attribute.String("http.method", r.Method),
			attribute.String("http.target", r.URL.Path),
			attribute.String("product.id", id),
		))
	defer span.End()

	slog.Info("request", "method", r.Method, "path", r.URL.Path, "product_id", id, "trace_id", span.SpanContext().TraceID())

	if maybeInjectFault(ctx, w, span) {
		return
	}

	proxyRequest(ctx, w, r, productCatalogURL+"/products/"+id)
}

// handleCart proxies cart requests to the cart/checkout service.
func handleCart(w http.ResponseWriter, r *http.Request) {
	ctx, span := tracer.Start(r.Context(), "POST /api/v1/cart",
		trace.WithAttributes(attribute.String("http.method", r.Method), attribute.String("http.target", "/api/v1/cart")))
	defer span.End()

	slog.Info("request", "method", r.Method, "path", "/api/v1/cart", "trace_id", span.SpanContext().TraceID())

	if maybeInjectFault(ctx, w, span) {
		return
	}

	proxyRequest(ctx, w, r, cartCheckoutURL+"/cart")
}

// handleCheckout proxies checkout requests to the cart/checkout service.
func handleCheckout(w http.ResponseWriter, r *http.Request) {
	ctx, span := tracer.Start(r.Context(), "POST /api/v1/checkout",
		trace.WithAttributes(attribute.String("http.method", r.Method), attribute.String("http.target", "/api/v1/checkout")))
	defer span.End()

	slog.Info("request", "method", r.Method, "path", "/api/v1/checkout", "trace_id", span.SpanContext().TraceID())

	if maybeInjectFault(ctx, w, span) {
		return
	}

	proxyRequest(ctx, w, r, cartCheckoutURL+"/checkout")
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

// proxyRequest forwards the request to the target URL and streams the response back.
func proxyRequest(ctx context.Context, w http.ResponseWriter, r *http.Request, targetURL string) {
	_, span := tracer.Start(ctx, "proxy_request",
		trace.WithAttributes(attribute.String("proxy.target", targetURL)))
	defer span.End()

	req, err := http.NewRequestWithContext(ctx, r.Method, targetURL, r.Body)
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
		slog.Error("upstream request failed", "error", err, "url", targetURL)
		http.Error(w, `{"error":"upstream service unavailable"}`, http.StatusBadGateway)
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
