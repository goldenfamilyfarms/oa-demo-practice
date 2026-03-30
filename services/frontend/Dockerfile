FROM golang:1.22-alpine AS builder

WORKDIR /build

# Copy shared otel-init module first (dependency)
COPY services/shared/otel-init/ /build/shared/otel-init/

# Copy frontend source
COPY services/frontend/go.mod services/frontend/go.sum* /build/frontend/
WORKDIR /build/frontend

# Fix replace directive for Docker build context
RUN sed -i 's|../shared/otel-init|/build/shared/otel-init|' go.mod

RUN go mod download
COPY services/frontend/ /build/frontend/
RUN CGO_ENABLED=0 GOOS=linux go build -o /frontend .

# --- Runtime ---
FROM alpine:3.20

RUN apk add --no-cache ca-certificates
COPY --from=builder /frontend /usr/local/bin/frontend

EXPOSE 8080
ENTRYPOINT ["frontend"]
