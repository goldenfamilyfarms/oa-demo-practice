package main

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"math/rand"
	"net/http"
	"os"
	"os/signal"
	"strconv"
	"sync"
	"syscall"
	"time"

	otelinit "github.com/ensemble-observability/otel-init"
	"go.opentelemetry.io/otel/attribute"
	"go.opentelemetry.io/otel/codes"
	"go.opentelemetry.io/otel/trace"
)

// --- Data models ---

type CartItem struct {
	ProductID string `json:"product_id"`
	Quantity  int    `json:"quantity"`
}

type Cart struct {
	Items []CartItem `json:"items"`
}

type OrderConfirmation struct {
	OrderID   string `json:"order_id"`
	Status    string `json:"status"`
	PaymentOK bool   `json:"payment_ok"`
	Items     int    `json:"items"`
}

// --- Globals ---

var (
	tracer     trace.Tracer
	errorRate  float64
	latencyMS  int
	paymentURL string

	mu   sync.Mutex
	cart Cart // single in-memory cart for demo simplicity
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

	tracer = otelinit.Tracer("cart-checkout")

	errorRate = envFloat("ERROR_RATE", 0.0)
	latencyMS = envInt("LATENCY_MS", 0)
	paymentURL = envStr("PAYMENT_URL", "http://payment:8084")

	mux := http.NewServeMux()
	mux.HandleFunc("/cart", handleCart)
	mux.HandleFunc("/checkout", handleCheckout)
	mux.HandleFunc("/healthz", handleHealthz)
	mux.Handle("/metrics", otelinit.MetricsHandler())

	srv := &http.Server{Addr: ":8083", Handler: mux}

	go func() {
		slog.Info("cart-checkout starting", "port", 8083, "error_rate", errorRate, "latency_ms", latencyMS)
		if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			slog.Error("server error", "error", err)
			os.Exit(1)
		}
	}()

	<-ctx.Done()
	slog.Info("shutting down cart-checkout")

	shutCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	srv.Shutdown(shutCtx)
}

// handleCart accepts POST to add items to the in-memory cart, returns current cart state.
func handleCart(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, `{"error":"method not allowed"}`, http.StatusMethodNotAllowed)
		return
	}

	ctx, span := tracer.Start(r.Context(), "POST /cart",
		trace.WithAttributes(attribute.String("http.method", r.Method), attribute.String("http.target", "/cart")))
	defer span.End()

	slog.Info("request", "method", r.Method, "path", "/cart", "trace_id", span.SpanContext().TraceID())

	if maybeInjectFault(ctx, w, span) {
		return
	}

	var item CartItem
	if err := json.NewDecoder(r.Body).Decode(&item); err != nil {
		span.RecordError(err)
		span.SetStatus(codes.Error, "invalid request body")
		http.Error(w, `{"error":"invalid request body"}`, http.StatusBadRequest)
		return
	}

	span.SetAttributes(
		attribute.String("cart.product_id", item.ProductID),
		attribute.Int("cart.quantity", item.Quantity),
	)

	// Simulate DB write for cart persistence.
	simulateDBWrite(ctx, "INSERT INTO cart_items (product_id, quantity) VALUES (?, ?)")

	mu.Lock()
	cart.Items = append(cart.Items, item)
	currentCart := cart
	mu.Unlock()

	slog.Info("item added to cart", "product_id", item.ProductID, "quantity", item.Quantity, "total_items", len(currentCart.Items))

	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusOK)
	json.NewEncoder(w).Encode(currentCart)
}

// handleCheckout simulates checkout: calls payment service, writes order to DB.
func handleCheckout(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, `{"error":"method not allowed"}`, http.StatusMethodNotAllowed)
		return
	}

	ctx, span := tracer.Start(r.Context(), "POST /checkout",
		trace.WithAttributes(attribute.String("http.method", r.Method), attribute.String("http.target", "/checkout")))
	defer span.End()

	mu.Lock()
	itemCount := len(cart.Items)
	mu.Unlock()

	slog.Info("request", "method", r.Method, "path", "/checkout", "cart_items", itemCount, "trace_id", span.SpanContext().TraceID())

	if maybeInjectFault(ctx, w, span) {
		return
	}

	// Simulate reading cart from DB.
	simulateDBRead(ctx, "SELECT * FROM cart_items WHERE session_id = ?")

	// Call payment service with trace context propagation.
	paymentOK := callPaymentService(ctx, span)

	// Simulate writing order to DB.
	simulateDBWrite(ctx, "INSERT INTO orders (id, status, items) VALUES (?, ?, ?)")

	orderID := fmt.Sprintf("ORD-%d", rand.Intn(100000))
	status := "confirmed"
	if !paymentOK {
		status = "payment_failed"
	}

	confirmation := OrderConfirmation{
		OrderID:   orderID,
		Status:    status,
		PaymentOK: paymentOK,
		Items:     itemCount,
	}

	span.SetAttributes(
		attribute.String("order.id", orderID),
		attribute.String("order.status", status),
		attribute.Bool("order.payment_ok", paymentOK),
		attribute.Int("order.items", itemCount),
	)

	// Clear cart after checkout.
	mu.Lock()
	cart = Cart{}
	mu.Unlock()

	slog.Info("checkout complete", "order_id", orderID, "status", status, "payment_ok", paymentOK)

	w.Header().Set("Content-Type", "application/json")
	if !paymentOK {
		w.WriteHeader(http.StatusPaymentRequired)
	} else {
		w.WriteHeader(http.StatusOK)
	}
	json.NewEncoder(w).Encode(confirmation)
}

// handleHealthz returns 200 OK for Kubernetes liveness/readiness probes.
func handleHealthz(w http.ResponseWriter, r *http.Request) {
	w.WriteHeader(http.StatusOK)
	w.Write([]byte("ok"))
}

// callPaymentService makes an HTTP POST to the payment service with trace context propagation.
func callPaymentService(ctx context.Context, parentSpan trace.Span) bool {
	ctx, span := tracer.Start(ctx, "call_payment_service",
		trace.WithAttributes(attribute.String("peer.service", "payment"), attribute.String("payment.url", paymentURL+"/pay")))
	defer span.End()

	payload := []byte(`{"amount":99.99,"currency":"USD"}`)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, paymentURL+"/pay", bytes.NewReader(payload))
	if err != nil {
		span.RecordError(err)
		span.SetStatus(codes.Error, err.Error())
		slog.Error("failed to create payment request", "error", err)
		return false
	}
	req.Header.Set("Content-Type", "application/json")

	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		span.RecordError(err)
		span.SetStatus(codes.Error, err.Error())
		slog.Error("payment service call failed", "error", err, "url", paymentURL+"/pay")
		return false
	}
	defer resp.Body.Close()

	body, _ := io.ReadAll(resp.Body)
	span.SetAttributes(attribute.Int("http.status_code", resp.StatusCode))

	if resp.StatusCode >= 400 {
		span.SetStatus(codes.Error, "payment failed")
		slog.Warn("payment failed", "status", resp.StatusCode, "body", string(body))
		return false
	}

	slog.Info("payment succeeded", "status", resp.StatusCode)
	return true
}

// simulateDBRead adds a child span simulating a database read with 10-50ms latency.
func simulateDBRead(ctx context.Context, query string) {
	_, span := tracer.Start(ctx, "db.query",
		trace.WithAttributes(attribute.String("db.statement", query), attribute.String("db.system", "postgresql"), attribute.String("db.operation", "SELECT")))
	defer span.End()

	delay := time.Duration(10+rand.Intn(41)) * time.Millisecond
	time.Sleep(delay)
	span.SetAttributes(attribute.Int("db.latency_ms", int(delay.Milliseconds())))
}

// simulateDBWrite adds a child span simulating a database write with 15-80ms latency.
func simulateDBWrite(ctx context.Context, query string) {
	_, span := tracer.Start(ctx, "db.exec",
		trace.WithAttributes(attribute.String("db.statement", query), attribute.String("db.system", "postgresql"), attribute.String("db.operation", "INSERT")))
	defer span.End()

	delay := time.Duration(15+rand.Intn(66)) * time.Millisecond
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
