# Ensemble Observability Demo — Top-level Makefile
# Requires: Terraform, Helm, kubectl, k6, Docker, cloud credentials in .env

SHELL := /bin/bash
.DEFAULT_GOAL := all

# Load .env if present (never committed)
ifneq (,$(wildcard .env))
  include .env
  export
endif

SCRIPTS_DIR := scripts

# ─── Primary targets ─────────────────────────────────────────────────────────

.PHONY: all setup destroy teardown validate load-normal load-peak load-degraded

## all: Full provisioning — Terraform → Helm → Alloy → Grafana Cloud
all:
	@echo "==> Provisioning complete environment..."
	@bash $(SCRIPTS_DIR)/setup.sh

## setup: Alias for all
setup: all

## destroy: Full teardown — removes all cloud resources
destroy:
	@echo "==> Tearing down environment..."
	@bash $(SCRIPTS_DIR)/teardown.sh

## teardown: Alias for destroy
teardown: destroy

## validate: Post-deploy health checks
validate:
	@echo "==> Running post-deploy validation..."
	@bash $(SCRIPTS_DIR)/validate.sh

# ─── Local Docker Compose targets ─────────────────────────────────────────────

## local-up: Build and start all services locally via Docker Compose
local-up:
	@bash $(SCRIPTS_DIR)/local-setup.sh

## local-down: Stop all local services
local-down:
	@bash $(SCRIPTS_DIR)/local-teardown.sh

## local-logs: Stream logs from all services
local-logs:
	docker compose logs -f --tail 100

## local-validate: Run health checks on local environment
local-validate:
	@bash $(SCRIPTS_DIR)/local-validate.sh

## local-degrade: Restart payment service with fault injection (30% errors, 2s latency)
local-degrade:
	@echo "==> Injecting faults into payment service..."
	docker compose -f docker-compose.yml -f docker-compose.degraded.yml up -d payment
	@echo "==> Payment service restarted with ERROR_RATE=0.30, LATENCY_MS=2000"

## local-recover: Restart payment service with no fault injection
local-recover:
	@echo "==> Recovering payment service..."
	docker compose up -d payment
	@echo "==> Payment service restarted with default settings"

# ─── Load test targets ───────────────────────────────────────────────────────

## load-normal: Steady-state traffic (~50 RPS)
load-normal:
	@echo "==> Running normal load test..."
	k6 run --env BASE_URL=http://localhost:8080 load-tests/normal.js

## load-peak: Black Friday surge (~500 RPS ramp)
load-peak:
	@echo "==> Running peak load test..."
	k6 run --env BASE_URL=http://localhost:8080 load-tests/peak.js

## load-degraded: Inject errors + latency spikes on payment service
load-degraded:
	@echo "==> Running degraded load test..."
	k6 run --env BASE_URL=http://localhost:8080 load-tests/degraded.js
