package main

import (
	"context"
	"encoding/json"
	"fmt"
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

// Product represents an item in the catalog.
type Product struct {
	ID          string  `json:"id"`
	Name        string  `json:"name"`
	Description string  `json:"description"`
	Price       float64 `json:"price"`
	Category    string  `json:"category"`
}

// In-memory product catalog (simulated database).
var catalog = []Product{
	{ID: "1", Name: "Classic Denim Jacket", Description: "Timeless denim jacket with a modern fit", Price: 89.99, Category: "outerwear"},
	{ID: "2", Name: "Merino Wool Sweater", Description: "Soft merino wool crew-neck sweater", Price: 64.50, Category: "knitwear"},
	{ID: "3", Name: "Slim Fit Chinos", Description: "Stretch cotton chinos in a slim silhouette", Price: 49.99, Category: "bottoms"},
	{ID: "4", Name: "Organic Cotton T-Shirt", Description: "Everyday essential tee in organic cotton", Price: 24.99, Category: "tops"},
	{ID: "5", Name: "Leather Chelsea Boots", Description: "Premium leather boots with elastic side panels", Price: 149.00, Category: "footwear"},
}

// catalogIndex provides O(1) lookup by product ID.
var catalogIndex map[string]Product

var (
	tracer    trace.Tracer
	errorRate float64
	latencyMS int
)

func init() {
	catalogIndex = make(map[string]Product, len(catalog))
	for _, p := range catalog {
		catalogIndex[p.ID] = p
	}
}

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	shutdown, err := otelinit.Init(ctx)
	if err != nil {
		slog.Error("otel init failed", "error", err)
		os.Exit(1)
	}
	defer shutdown.Shutdown(ctx)

	tracer = otelinit.Tracer("product-catalog")

	errorRate = envFloat("ERROR_RATE", 0.0)
	latencyMS = envInt("LATENCY_MS", 0)

	mux := http.NewServeMux()
	mux.HandleFunc("/products/", handleProductByID)
	mux.HandleFunc("/products", handleProducts)
	mux.HandleFunc("/healthz", handleHealthz)
	mux.Handle("/metrics", otelinit.MetricsHandler())

	srv := &http.Server{Addr: ":8082", Handler: mux}

	go func() {
		slog.Info("product-catalog starting", "port", 8082, "error_rate", errorRate, "latency_ms", latencyMS)
		if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			slog.Error("server error", "error", err)
			os.Exit(1)
		}
	}()

	<-ctx.Done()
	slog.Info("shutting down product-catalog")

	shutCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	srv.Shutdown(shutCtx)
}

// handleProducts returns the full product catalog as JSON.
func handleProducts(w http.ResponseWriter, r *http.Request) {
	ctx, span := tracer.Start(r.Context(), "GET /products",
		trace.WithAttributes(attribute.String("http.method", r.Method), attribute.String("http.target", "/products")))
	defer span.End()

	slog.Info("request", "method", r.Method, "path", "/products", "trace_id", span.SpanContext().TraceID())

	if maybeInjectFault(ctx, w, span) {
		return
	}

	// Simulate database read latency (10-50ms).
	simulateDBRead(ctx, "SELECT * FROM products")

	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusOK)
	json.NewEncoder(w).Encode(catalog)
}

// handleProductByID returns a single product by ID, or 404 if not found.
func handleProductByID(w http.ResponseWriter, r *http.Request) {
	id := strings.TrimPrefix(r.URL.Path, "/products/")

	ctx, span := tracer.Start(r.Context(), "GET /products/{id}",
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

	// Simulate database read latency (10-50ms).
	simulateDBRead(ctx, "SELECT * FROM products WHERE id = ?")

	product, ok := catalogIndex[id]
	if !ok {
		span.SetStatus(codes.Error, "product not found")
		span.SetAttributes(attribute.Bool("product.found", false))
		slog.Warn("product not found", "product_id", id)
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusNotFound)
		w.Write([]byte(`{"error":"product not found"}`))
		return
	}

	span.SetAttributes(attribute.Bool("product.found", true))

	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusOK)
	json.NewEncoder(w).Encode(product)
}

// handleHealthz returns 200 OK for Kubernetes liveness/readiness probes.
func handleHealthz(w http.ResponseWriter, r *http.Request) {
	w.WriteHeader(http.StatusOK)
	w.Write([]byte("ok"))
}

// simulateDBRead adds a child span simulating a database query with 10-50ms latency.
func simulateDBRead(ctx context.Context, query string) {
	_, span := tracer.Start(ctx, "db.query",
		trace.WithAttributes(attribute.String("db.statement", query), attribute.String("db.system", "postgresql")))
	defer span.End()

	delay := time.Duration(10+rand.Intn(41)) * time.Millisecond
	time.Sleep(delay)
	span.SetAttributes(attribute.Int("db.latency_ms", int(delay.Milliseconds())))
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
