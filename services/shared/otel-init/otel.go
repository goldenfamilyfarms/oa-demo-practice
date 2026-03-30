// Package otelinit provides shared OpenTelemetry initialization for all
// Ensemble demo Go services. It configures OTLP trace export, Prometheus
// metrics, and structured JSON logging from two env vars:
//
//	OTEL_EXPORTER_OTLP_ENDPOINT — gRPC endpoint for trace export (default: localhost:4317)
//	OTEL_SERVICE_NAME           — logical service name (default: unknown-service)
package otelinit

import (
	"context"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"time"

	"github.com/prometheus/client_golang/prometheus/promhttp"
	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/exporters/otlp/otlptrace/otlptracegrpc"
	"go.opentelemetry.io/otel/exporters/prometheus"
	sdkmetric "go.opentelemetry.io/otel/sdk/metric"
	"go.opentelemetry.io/otel/sdk/resource"
	sdktrace "go.opentelemetry.io/otel/sdk/trace"
	semconv "go.opentelemetry.io/otel/semconv/v1.26.0"
	"go.opentelemetry.io/otel/trace"
	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
)

// Shutdown holds cleanup functions returned by Init.
type Shutdown struct {
	tracerProvider *sdktrace.TracerProvider
	meterProvider  *sdkmetric.MeterProvider
}

// Shutdown gracefully flushes and shuts down the trace and metric providers.
// Call this in a defer from main().
func (s *Shutdown) Shutdown(ctx context.Context) error {
	var firstErr error
	if s.tracerProvider != nil {
		if err := s.tracerProvider.Shutdown(ctx); err != nil && firstErr == nil {
			firstErr = fmt.Errorf("tracer shutdown: %w", err)
		}
	}
	if s.meterProvider != nil {
		if err := s.meterProvider.Shutdown(ctx); err != nil && firstErr == nil {
			firstErr = fmt.Errorf("meter shutdown: %w", err)
		}
	}
	return firstErr
}

// Init bootstraps OpenTelemetry for the calling service:
//   - OTLP gRPC trace exporter → OTEL_EXPORTER_OTLP_ENDPOINT
//   - Prometheus metric exporter (scraped via MetricsHandler)
//   - Structured JSON logger on stdout
//
// Returns a Shutdown handle for graceful cleanup.
func Init(ctx context.Context) (*Shutdown, error) {
	serviceName := envOrDefault("OTEL_SERVICE_NAME", "unknown-service")
	otlpEndpoint := envOrDefault("OTEL_EXPORTER_OTLP_ENDPOINT", "localhost:4317")

	// --- Resource ---
	res, err := resource.Merge(
		resource.Default(),
		resource.NewWithAttributes(
			semconv.SchemaURL,
			semconv.ServiceNameKey.String(serviceName),
		),
	)
	if err != nil {
		return nil, fmt.Errorf("otel resource: %w", err)
	}

	// --- Traces (OTLP gRPC) ---
	conn, err := grpc.NewClient(otlpEndpoint,
		grpc.WithTransportCredentials(insecure.NewCredentials()),
	)
	if err != nil {
		return nil, fmt.Errorf("grpc dial %s: %w", otlpEndpoint, err)
	}

	traceExporter, err := otlptracegrpc.New(ctx, otlptracegrpc.WithGRPCConn(conn))
	if err != nil {
		return nil, fmt.Errorf("otlp trace exporter: %w", err)
	}

	tp := sdktrace.NewTracerProvider(
		sdktrace.WithBatcher(traceExporter, sdktrace.WithBatchTimeout(5*time.Second)),
		sdktrace.WithResource(res),
	)
	otel.SetTracerProvider(tp)

	// --- Metrics (Prometheus) ---
	promExporter, err := prometheus.New()
	if err != nil {
		return nil, fmt.Errorf("prometheus exporter: %w", err)
	}

	mp := sdkmetric.NewMeterProvider(
		sdkmetric.WithReader(promExporter),
		sdkmetric.WithResource(res),
	)
	otel.SetMeterProvider(mp)

	// --- Structured JSON Logger ---
	logger := slog.New(slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{
		Level: slog.LevelInfo,
	})).With("service", serviceName)
	slog.SetDefault(logger)

	slog.Info("otel initialized",
		"otlp_endpoint", otlpEndpoint,
		"service", serviceName,
	)

	return &Shutdown{
		tracerProvider: tp,
		meterProvider:  mp,
	}, nil
}

// Tracer returns a named tracer for creating spans. Typical usage:
//
//	tracer := otelinit.Tracer("my-service")
//	ctx, span := tracer.Start(ctx, "operation-name")
//	defer span.End()
func Tracer(name string) trace.Tracer {
	return otel.Tracer(name)
}

// MetricsHandler returns an http.Handler that serves Prometheus metrics.
// Mount it on your mux at "/metrics".
func MetricsHandler() http.Handler {
	return promhttp.Handler()
}

// Logger returns the default structured JSON logger. Convenience wrapper
// so callers don't need to import log/slog directly.
func Logger() *slog.Logger {
	return slog.Default()
}

func envOrDefault(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}
