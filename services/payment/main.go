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
	"syscall"
	"time"

	otelinit "github.com/ensemble-observability/otel-init"
	"go.opentelemetry.io/otel/attribute"
	"go.opentelemetry.io/otel/codes"
	"go.opentelemetry.io/otel/trace"
)

// --- Data models ---

type PayRequest struct {
	Amount   float64 `json:"amount"`
	Currency string  `json:"currency"`
}

type PayResponse struct {
	TransactionID string  `json:"transaction_id"`
	Status        string  `json:"status"`
	Amount        float64 `json:"amount"`
	Currency      string  `json:"currency"`
}

type RefundRequest struct {
	OrderID string `json:"order_id"`
}

type RefundResponse struct {
	RefundID string `json:"refund_id"`
	OrderID  string `json:"order_id"`
	Status   string `json:"status"`
}

// --- Globals ---

var (
	tracer    trace.Tracer
	errorRate float64
	latencyMS int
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

	tracer = otelinit.Tracer("payment")

	errorRate = envFloat("ERROR_RATE", 0.0)
	latencyMS = envInt("LATENCY_MS", 0)

	mux := http.NewServeMux()
	mux.HandleFunc("/pay", handlePay)
	mux.HandleFunc("/refund", handleRefund)
	mux.HandleFunc("/healthz", handleHealthz)
	mux.Handle("/metrics", otelinit.MetricsHandler())

	srv := &http.Server{Addr: ":8084", Handler: mux}

	go func() {
		slog.Info("payment starting", "port", 8084, "error_rate", errorRate, "latency_ms", latencyMS)
		if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			slog.Error("server error", "error", err)
			os.Exit(1)
		}
	}()

	<-ctx.Done()
	slog.Info("shutting down payment")

	shutCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	srv.Shutdown(shutCtx)
}

// handlePay simulates processing a payment through an external gateway.
func handlePay(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, `{"error":"method not allowed"}`, http.StatusMethodNotAllowed)
		return
	}

	ctx, span := tracer.Start(r.Context(), "POST /pay",
		trace.WithAttributes(attribute.String("http.method", r.Method), attribute.String("http.target", "/pay")))
	defer span.End()

	slog.Info("request", "method", r.Method, "path", "/pay", "trace_id", span.SpanContext().TraceID())

	if maybeInjectFault(ctx, w, span) {
		return
	}

	var req PayRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		span.RecordError(err)
		span.SetStatus(codes.Error, "invalid request body")
		http.Error(w, `{"error":"invalid request body"}`, http.StatusBadRequest)
		return
	}

	span.SetAttributes(
		attribute.Float64("payment.amount", req.Amount),
		attribute.String("payment.currency", req.Currency),
	)

	// Simulate external payment gateway call (50-200ms — longer than DB reads).
	gatewayOK := simulateGatewayCall(ctx, "charge", req.Amount, req.Currency)

	txnID := fmt.Sprintf("TXN-%d", rand.Intn(1000000))
	status := "approved"
	if !gatewayOK {
		status = "declined"
	}

	resp := PayResponse{
		TransactionID: txnID,
		Status:        status,
		Amount:        req.Amount,
		Currency:      req.Currency,
	}

	span.SetAttributes(
		attribute.String("payment.transaction_id", txnID),
		attribute.String("payment.status", status),
	)

	slog.Info("payment processed", "transaction_id", txnID, "status", status, "amount", req.Amount, "currency", req.Currency)

	w.Header().Set("Content-Type", "application/json")
	if !gatewayOK {
		w.WriteHeader(http.StatusPaymentRequired)
	} else {
		w.WriteHeader(http.StatusOK)
	}
	json.NewEncoder(w).Encode(resp)
}

// handleRefund simulates processing a refund through the external gateway.
func handleRefund(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, `{"error":"method not allowed"}`, http.StatusMethodNotAllowed)
		return
	}

	ctx, span := tracer.Start(r.Context(), "POST /refund",
		trace.WithAttributes(attribute.String("http.method", r.Method), attribute.String("http.target", "/refund")))
	defer span.End()

	slog.Info("request", "method", r.Method, "path", "/refund", "trace_id", span.SpanContext().TraceID())

	if maybeInjectFault(ctx, w, span) {
		return
	}

	var req RefundRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		span.RecordError(err)
		span.SetStatus(codes.Error, "invalid request body")
		http.Error(w, `{"error":"invalid request body"}`, http.StatusBadRequest)
		return
	}

	span.SetAttributes(attribute.String("refund.order_id", req.OrderID))

	// Simulate external refund gateway call (100-300ms — slower than charge).
	simulateGatewayCall(ctx, "refund", 0, "")

	refundID := fmt.Sprintf("REF-%d", rand.Intn(1000000))

	resp := RefundResponse{
		RefundID: refundID,
		OrderID:  req.OrderID,
		Status:   "refunded",
	}

	span.SetAttributes(
		attribute.String("refund.refund_id", refundID),
		attribute.String("refund.status", "refunded"),
	)

	slog.Info("refund processed", "refund_id", refundID, "order_id", req.OrderID)

	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusOK)
	json.NewEncoder(w).Encode(resp)
}

// handleHealthz returns 200 OK for Kubernetes liveness/readiness probes.
func handleHealthz(w http.ResponseWriter, r *http.Request) {
	w.WriteHeader(http.StatusOK)
	w.Write([]byte("ok"))
}

// simulateGatewayCall adds a child span simulating an external payment gateway call.
// Charge operations take 50-200ms; refund operations take 100-300ms.
// These are intentionally longer than DB reads to produce interesting traces.
func simulateGatewayCall(ctx context.Context, operation string, amount float64, currency string) bool {
	_, span := tracer.Start(ctx, "external.payment_gateway",
		trace.WithAttributes(
			attribute.String("gateway.operation", operation),
			attribute.String("peer.service", "external-payment-gateway"),
		))
	defer span.End()

	var delay time.Duration
	switch operation {
	case "charge":
		delay = time.Duration(50+rand.Intn(151)) * time.Millisecond // 50-200ms
		span.SetAttributes(
			attribute.Float64("gateway.amount", amount),
			attribute.String("gateway.currency", currency),
		)
	case "refund":
		delay = time.Duration(100+rand.Intn(201)) * time.Millisecond // 100-300ms
	default:
		delay = 75 * time.Millisecond
	}

	time.Sleep(delay)
	span.SetAttributes(attribute.Int("gateway.latency_ms", int(delay.Milliseconds())))

	// Small random chance of gateway decline (separate from injected errors).
	if operation == "charge" && rand.Float64() < 0.02 {
		span.SetStatus(codes.Error, "gateway declined")
		span.SetAttributes(attribute.String("gateway.decline_reason", "insufficient_funds"))
		slog.Warn("gateway declined payment", "reason", "insufficient_funds")
		return false
	}

	return true
}

// maybeInjectFault injects configurable errors and latency for demo scenarios.
// This is the PRIMARY injection point for the degraded demo scenario.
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
		http.Error(w, `{"error":"payment gateway error (injected)"}`, http.StatusInternalServerError)
		return true
	}
	return false
}

// --- env helpers ---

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
