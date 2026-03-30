FROM golang:1.22-alpine AS builder

WORKDIR /build

# Copy shared otel-init module first (dependency)
COPY services/shared/otel-init/ /build/shared/otel-init/

# Copy cart-checkout source
COPY services/cart-checkout/go.mod services/cart-checkout/go.sum* /build/cart-checkout/
WORKDIR /build/cart-checkout

# Fix replace directive for Docker build context
RUN sed -i 's|../shared/otel-init|/build/shared/otel-init|' go.mod

RUN go mod download
COPY services/cart-checkout/ /build/cart-checkout/
RUN CGO_ENABLED=0 GOOS=linux go build -o /cart-checkout .

# --- Runtime ---
FROM alpine:3.20

RUN apk add --no-cache ca-certificates
COPY --from=builder /cart-checkout /usr/local/bin/cart-checkout

EXPOSE 8083
ENTRYPOINT ["cart-checkout"]
