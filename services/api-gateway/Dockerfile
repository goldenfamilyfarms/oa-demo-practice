FROM golang:1.22-alpine AS builder

WORKDIR /build

# Copy shared otel-init module first (dependency)
COPY services/shared/otel-init/ /build/shared/otel-init/

# Copy api-gateway source
COPY services/api-gateway/go.mod services/api-gateway/go.sum* /build/api-gateway/
WORKDIR /build/api-gateway

# Fix replace directive for Docker build context
RUN sed -i 's|../shared/otel-init|/build/shared/otel-init|' go.mod

RUN go mod download
COPY services/api-gateway/ /build/api-gateway/
RUN CGO_ENABLED=0 GOOS=linux go build -o /api-gateway .

# --- Runtime ---
FROM alpine:3.20

RUN apk add --no-cache ca-certificates
COPY --from=builder /api-gateway /usr/local/bin/api-gateway

EXPOSE 8081
ENTRYPOINT ["api-gateway"]
