FROM golang:1.22-alpine AS builder

WORKDIR /build

# Copy shared otel-init module first (dependency)
COPY services/shared/otel-init/ /build/shared/otel-init/

# Copy product-catalog source
COPY services/product-catalog/go.mod services/product-catalog/go.sum* /build/product-catalog/
WORKDIR /build/product-catalog

# Fix replace directive for Docker build context
RUN sed -i 's|../shared/otel-init|/build/shared/otel-init|' go.mod

RUN go mod download
COPY services/product-catalog/ /build/product-catalog/
RUN CGO_ENABLED=0 GOOS=linux go build -o /product-catalog .

# --- Runtime ---
FROM alpine:3.20

RUN apk add --no-cache ca-certificates
COPY --from=builder /product-catalog /usr/local/bin/product-catalog

EXPOSE 8082
ENTRYPOINT ["product-catalog"]
