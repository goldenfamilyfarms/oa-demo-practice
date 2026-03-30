# Global CLI Commands — Ensemble Observability Demo

## Local Docker Compose Deployment

### Build and start all services

- **Command**: `docker compose up --build -d`
- **Context**: LOCAL
- **Purpose**: Build all 5 Go microservices + start Grafana Alloy, shipping telemetry to Grafana Cloud
- **Flags**: `--build` forces image rebuild, `-d` runs detached
- **Preconditions**: Docker running, `.env` file populated with Grafana Cloud credentials
- **Expected result**: 6 containers running (frontend, api-gateway, product-catalog, cart-checkout, payment, alloy)

### Stop all services

- **Command**: `docker compose down`
- **Context**: LOCAL
- **Purpose**: Stop and remove all containers and networks
- **Flags**: None
- **Preconditions**: Services running via `docker compose up`
- **Expected result**: All containers stopped, networks removed

### View service logs

- **Command**: `docker compose logs -f --tail 100`
- **Context**: LOCAL
- **Purpose**: Stream live logs from all services (structured JSON)
- **Flags**: `-f` follows output, `--tail 100` shows last 100 lines
- **Preconditions**: Services running
- **Expected result**: JSON log output from all services with trace_id fields

### View single service logs

- **Command**: `docker compose logs -f payment`
- **Context**: LOCAL
- **Purpose**: Stream logs from payment service only (useful during degraded scenario)
- **Flags**: `-f` follows output
- **Preconditions**: Services running
- **Expected result**: Payment service JSON logs

### Check Alloy health

- **Command**: `curl http://localhost:12345/ready`
- **Context**: LOCAL
- **Purpose**: Verify Alloy is running and ready to receive/forward telemetry
- **Flags**: None
- **Preconditions**: Alloy container running
- **Expected result**: HTTP 200 response

## Load Testing

### Normal traffic (~50 RPS, 10 min)

- **Command**: `k6 run --env BASE_URL=http://localhost:8080 load-tests/normal.js`
- **Context**: LOCAL
- **Purpose**: Generate steady-state baseline traffic for dashboard population
- **Flags**: `--env BASE_URL` overrides default target to localhost
- **Preconditions**: Services running via Docker Compose, k6 installed
- **Expected result**: ~50 RPS for 10 minutes, <5% error rate

### Peak traffic / Black Friday (~500 RPS, 15 min)

- **Command**: `k6 run --env BASE_URL=http://localhost:8080 load-tests/peak.js`
- **Context**: LOCAL
- **Purpose**: Simulate Black Friday traffic surge for demo
- **Flags**: `--env BASE_URL` overrides default target to localhost
- **Preconditions**: Services running, baseline traffic recommended first
- **Expected result**: Ramp to 500 VUs, higher error rates under load

### Degraded scenario (payment failures via compose override)

- **Command**: `docker compose -f docker-compose.yml -f docker-compose.degraded.yml up -d payment`
- **Context**: LOCAL
- **Purpose**: Restart payment service with 30% error rate and 2s added latency using compose overlay
- **Flags**: `-f` specifies compose files in order (base + overlay), `-d` detached
- **Preconditions**: Services running via `docker compose up`
- **Expected result**: Payment service restarts with ERROR_RATE=0.30, LATENCY_MS=2000

### Recover from degraded scenario

- **Command**: `docker compose up -d payment`
- **Context**: LOCAL
- **Purpose**: Restart payment service with default settings (no fault injection)
- **Flags**: `-d` detached
- **Preconditions**: Payment running in degraded mode
- **Expected result**: Payment service restarts with ERROR_RATE=0.0, LATENCY_MS=0

### Run degraded load test

- **Command**: `k6 run --env BASE_URL=http://localhost:8080 load-tests/degraded.js`
- **Context**: LOCAL
- **Purpose**: Generate checkout-heavy traffic to expose payment degradation
- **Flags**: `--env BASE_URL` overrides default target to localhost
- **Preconditions**: Payment service running with fault injection enabled
- **Expected result**: ~100 RPS, 30-50% checkout errors, visible in dashboards

## Service Health Checks

### Verify all services responding

- **Command**: `for port in 8080 8081 8082 8083 8084; do echo "Port $port: $(curl -s -o /dev/null -w '%{http_code}' http://localhost:$port/healthz)"; done`
- **Context**: LOCAL
- **Purpose**: Quick health check across all 5 services
- **Flags**: `-s` silent, `-o /dev/null` discard body, `-w` print status code
- **Preconditions**: Services running
- **Expected result**: All ports return 200

### Check Prometheus metrics endpoint

- **Command**: `curl -s http://localhost:8080/metrics | head -20`
- **Context**: LOCAL
- **Purpose**: Verify Prometheus metrics are being exposed by frontend
- **Flags**: `-s` silent, `head -20` first 20 lines
- **Preconditions**: Frontend service running
- **Expected result**: Prometheus text format metrics output
