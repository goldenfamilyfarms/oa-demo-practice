FROM golang:1.22-alpine AS builder

WORKDIR /build

# Copy shared otel-init module first (dependency)
COPY services/shared/otel-init/ /build/shared/otel-init/

# Copy payment source
COPY services/payment/go.mod services/payment/go.sum* /build/payment/
WORKDIR /build/payment

# Fix replace directive for Docker build context
RUN sed -i 's|../shared/otel-init|/build/shared/otel-init|' go.mod

RUN go mod download
COPY services/payment/ /build/payment/
RUN CGO_ENABLED=0 GOOS=linux go build -o /payment .

# --- Runtime ---
FROM alpine:3.20

RUN apk add --no-cache ca-certificates
COPY --from=builder /payment /usr/local/bin/payment

EXPOSE 8084
ENTRYPOINT ["payment"]
