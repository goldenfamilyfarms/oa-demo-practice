# Implementation Plan: Ensemble Observability Demo

## Overview

Phased implementation of a Grafana Cloud observability demo for a 90-minute Observability Architect interview. Phase 1 produces discovery documents, Phase 2 builds a mock Kubernetes e-commerce environment (Go services, Helm, Terraform), and Phase 3 wires Grafana Cloud instrumentation, dashboards, alerts, SLOs, and presentation materials. Python (Hypothesis) is used for property-based and unit tests.

## Tasks

- [x] 1. Project scaffolding and shared infrastructure
  - [x] 1.1 Create root project structure, Makefile, README, and .env.example
    - Create directory tree matching the design: `docs/`, `infra/`, `services/`, `grafana/`, `load-tests/`, `scripts/`
    - Write `Makefile` with targets: `all`, `destroy`, `setup`, `teardown`, `validate`, `load-normal`, `load-peak`, `load-degraded`
    - Write `README.md` documenting prerequisites (Terraform, Helm, kubectl, k6, Docker, cloud credentials)
    - Write `.env.example` with all required env vars (GRAFANA_CLOUD_API_KEY, AKS_RESOURCE_GROUP, AWS_REGION, SLACK_WEBHOOK_URL, PAGERDUTY_INTEGRATION_KEY, etc.) — no hardcoded secrets
    - _Requirements: 9.1, 9.2, 9.6_

  - [x] 1.2 Create setup.sh, teardown.sh, and validate.sh scripts
    - `scripts/setup.sh`: orchestrates full provisioning (Terraform → Helm → Alloy → Grafana Cloud), retries failed steps up to 3 times with exponential backoff, logs failures and continues for non-blocking errors
    - `scripts/teardown.sh`: destroys all cloud resources, runs `terraform state list` post-destroy, reports orphaned resources, force-deletes stuck namespaces after 60s
    - `scripts/validate.sh`: post-deploy health checks — verifies services running, Alloy collecting, dashboards accessible
    - All scripts source `.env` for credentials, fail fast on missing required vars
    - _Requirements: 9.1, 9.4, 9.5, 9.6_

  - [ ]* 1.3 Write property test for no hardcoded secrets (Property 19)
    - **Property 19: No hardcoded secrets**
    - Scan all source files (Terraform, Helm, K8s manifests, scripts, service code) for credential patterns; verify none contain hardcoded secret values
    - **Validates: Requirements 9.6**

  - [ ]* 1.4 Write unit tests for Makefile targets and script error handling
    - Verify Makefile has `all` and `destroy` targets
    - Verify README lists prerequisites
    - Verify teardown script exists and is executable
    - Verify setup.sh retry logic (mock failure injection)
    - _Requirements: 9.1, 9.2, 9.4, 9.5_

- [x] 2. Phase 1 — Discovery documents
  - [x] 2.1 Create current-architecture.md
    - Write `docs/discovery/current-architecture.md` with: infrastructure tier descriptions (web, application, data, CDN/edge), monitoring tool inventory (InfluxDB, Splunk, New Relic) with roles and coverage gaps, Mermaid architecture diagram, minimum 5 observability blind spots with descriptions and impact, assumptions section clearly separated from facts
    - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5_

  - [ ]* 2.2 Write property test for architecture document completeness (Property 1)
    - **Property 1: Architecture document completeness**
    - Verify output contains all infrastructure tiers (web, application, data, CDN/edge) and all monitoring tools (InfluxDB, Splunk, New Relic) with roles and coverage gaps
    - **Validates: Requirements 1.1, 1.2**

  - [ ]* 2.3 Write property test for observability blind spots minimum count (Property 2)
    - **Property 2: Observability blind spots minimum count**
    - Verify blind spots list contains at least 5 distinct entries, each with description and impact
    - **Validates: Requirements 1.4**

  - [x] 2.4 Create discovery-questions.md
    - Write `docs/discovery/discovery-questions.md` with: questions across 8+ domains (monitoring stack, incident management, deployment pipeline, infra topology, app architecture, SLOs/SLIs, team structure, business priorities), priority-ordered within each domain, follow-up questions per primary question, Black Friday-specific questions, MELT pillar tags, pain point annotations
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6_

  - [ ]* 2.5 Write property tests for discovery questions (Properties 3, 4, 5)
    - **Property 3: Question structural completeness** — verify domain count >= 8 and valid MELT tags on all questions
    - **Property 4: Question priority ordering** — verify questions within each domain are ordered by priority (non-decreasing)
    - **Property 5: Follow-up question coverage** — verify each primary question has at least one follow-up
    - **Validates: Requirements 2.1, 2.2, 2.3, 2.5**

  - [x] 2.6 Create gap-analysis.md
    - Write `docs/discovery/gap-analysis.md` with: MELT pillar coverage assessment, tool overlap/fragmentation analysis (InfluxDB, Splunk, New Relic), Black Friday incident impact assessment, severity-rated gaps (Critical/High/Medium/Low), correlation matrix (tools × observability domains)
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5_

  - [ ]* 2.7 Write property test for gap analysis completeness (Property 6)
    - **Property 6: Gap analysis completeness**
    - Verify every gap entry has a valid severity rating and the analysis covers all four MELT pillars
    - **Validates: Requirements 3.1, 3.4**

- [x] 3. Checkpoint — Discovery documents complete
  - Ensure all Phase 1 documents exist and pass validation. Ensure all tests pass, ask the user if questions arise.

- [x] 4. Phase 2 — Mock environment infrastructure (Terraform + Helm)
  - [x] 4.1 Create Terraform root module and provider configuration
    - Write `infra/terraform/main.tf`, `variables.tf`, `outputs.tf`, `providers.tf`
    - Configure providers: AzureRM, AWS, Kubernetes, Helm
    - All secrets via variables sourced from env vars — no hardcoded values
    - _Requirements: 4.5, 4.7, 9.6_

  - [x] 4.2 Create Terraform modules for AKS and AWS
    - Write `infra/terraform/modules/aks/` — AKS cluster provisioning (resource group, cluster, node pool)
    - Write `infra/terraform/modules/aws/` — AWS EKS or namespace simulation for multi-cloud topology
    - Output cluster endpoints and credential references
    - _Requirements: 4.1, 4.7_

  - [x] 4.3 Create Kubernetes namespace and network policy manifests
    - Write `infra/k8s/namespaces.yaml` — `aks-primary` and `aws-secondary` namespaces
    - Write `infra/k8s/network-policies.yaml` — basic network policies for service isolation
    - _Requirements: 4.7_

  - [x] 4.4 Create Helm chart for ensemble services
    - Write `infra/helm/ensemble-services/Chart.yaml`, `values.yaml`, `values-aks.yaml`, `values-aws.yaml`
    - Write templates: `frontend.yaml`, `api-gateway.yaml`, `product-catalog.yaml`, `cart-checkout.yaml`, `payment.yaml`, `database.yaml`
    - Each template includes: deployment, service, configurable replicas, resource limits, OTel env vars, `grafana.com/scrape: "true"` annotation, cluster/namespace labels
    - Error injection env vars: `ERROR_RATE`, `LATENCY_MS`
    - _Requirements: 4.2, 4.4, 4.5, 4.6, 4.7_

  - [ ]* 4.5 Write property tests for infrastructure (Properties 7, 8)
    - **Property 7: Service tier coverage** — verify Helm chart defines at least 6 distinct service tiers (frontend, api-gateway, product-catalog, cart-checkout, payment, database)
    - **Property 8: Multi-cloud topology labeling** — verify all K8s resources carry a cluster label (`aks-primary` or `aws-secondary`) and are namespace-separated
    - **Validates: Requirements 4.2, 4.7**

- [x] 5. Phase 2 — Mock services (Go/Python stubs)
  - [x] 5.1 Create shared OpenTelemetry initialization module
    - Write `services/shared/otel-init/` — shared OTel setup for Go services
    - Configure OTLP exporter (traces), Prometheus metrics endpoint (`/metrics`), structured JSON log output to stdout
    - Read `OTEL_EXPORTER_OTLP_ENDPOINT` and `OTEL_SERVICE_NAME` from env vars
    - _Requirements: 4.4, 5.2_

  - [x] 5.2 Implement web frontend service
    - Write `services/frontend/main.go` and `Dockerfile`
    - Endpoints: `GET /`, `GET /products`, `GET /cart` — proxies to API Gateway
    - Integrates shared OTel init, emits metrics/logs/traces
    - Configurable `ERROR_RATE` and `LATENCY_MS` for demo scenarios
    - Port 8080
    - _Requirements: 4.2, 4.4_

  - [x] 5.3 Implement API gateway service
    - Write `services/api-gateway/main.go` and `Dockerfile`
    - Endpoints: `GET /api/v1/*` — routes to Product Catalog and Cart/Checkout
    - Integrates shared OTel init, emits metrics/logs/traces
    - Port 8081
    - _Requirements: 4.2, 4.4_

  - [x] 5.4 Implement product catalog service
    - Write `services/product-catalog/main.go` and `Dockerfile`
    - Endpoints: `GET /products`, `GET /products/{id}` — reads from database
    - Integrates shared OTel init, emits metrics/logs/traces
    - Port 8082
    - _Requirements: 4.2, 4.4_

  - [x] 5.5 Implement cart/checkout service
    - Write `services/cart-checkout/main.go` and `Dockerfile`
    - Endpoints: `POST /cart`, `POST /checkout` — calls Payment service and Database
    - Integrates shared OTel init, emits metrics/logs/traces
    - Port 8083
    - _Requirements: 4.2, 4.4_

  - [x] 5.6 Implement payment service
    - Write `services/payment/main.go` and `Dockerfile`
    - Endpoints: `POST /pay`, `POST /refund` — simulates external payment gateway
    - Integrates shared OTel init, emits metrics/logs/traces
    - Configurable error/latency injection (primary target for degraded scenario)
    - Port 8084
    - _Requirements: 4.2, 4.4_

  - [ ]* 5.7 Write property test for MELT telemetry emission (Property 10)
    - **Property 10: MELT telemetry emission**
    - Verify each service config includes Prometheus metrics on `/metrics`, structured JSON logs to stdout, and OTLP trace export
    - **Validates: Requirements 4.4**

- [x] 6. Phase 2 — Load generator (k6)
  - [x] 6.1 Create k6 load test scripts
    - Write `load-tests/normal.js` — steady-state ~50 RPS against frontend
    - Write `load-tests/peak.js` — Black Friday surge ramp to ~500 RPS
    - Write `load-tests/degraded.js` — inject 5xx errors + latency spikes on payment service
    - Each script defines stages with duration and target RPS
    - _Requirements: 4.3_

  - [ ]* 6.2 Write property test for traffic scenario coverage (Property 9)
    - **Property 9: Traffic scenario coverage**
    - Verify load test config defines at least 3 distinct scenario types (normal, peak, degraded) with appropriate RPS targets and durations
    - **Validates: Requirements 4.3**

- [x] 7. Checkpoint — Mock environment complete
  - Ensure all Terraform, Helm, services, and load tests are in place. Ensure all tests pass, ask the user if questions arise.

- [x] 8. Phase 3 — Grafana Alloy configuration
  - [x] 8.1 Create Alloy pipeline configuration
    - Write `grafana/alloy/config.alloy` with:
      - Kubernetes service discovery (auto-detect pods with `grafana.com/scrape: "true"`)
      - Prometheus scrape → remote_write to Mimir
      - Kubernetes log collection → Loki push
      - OTLP receiver → Tempo push
      - Label injection: `cluster`, `namespace`, `service`, `environment`
    - _Requirements: 5.1, 5.2, 5.3, 5.4, 5.5_

  - [ ]* 8.2 Write property test for telemetry pipeline correctness (Property 11)
    - **Property 11: Telemetry pipeline correctness**
    - Verify Alloy config routes metrics to Mimir, logs to Loki, traces to Tempo with service labels preserved
    - **Validates: Requirements 5.2, 5.3**

- [x] 9. Phase 3 — Grafana Cloud Terraform provisioning
  - [x] 9.1 Create Grafana Cloud Terraform configuration
    - Write `grafana/terraform/grafana-cloud.tf` — Grafana Cloud stack provisioning, provider config
    - Write `grafana/terraform/notification.tf` — Slack webhook + PagerDuty notification channels
    - All credentials via env vars
    - _Requirements: 5.6, 7.5, 9.6_

  - [x] 9.2 Create alert rules Terraform configuration
    - Write `grafana/terraform/alerts.tf` with:
      - Error rate alert: `rate(http_requests_total{status=~"5.."}[5m]) / rate(http_requests_total[5m]) > 0.01` (Critical)
      - Latency degradation: p99 > 2x baseline (Warning)
      - CPU saturation: > 80% (Warning)
      - Memory saturation: > 80% (Warning)
      - Checkout SLO burn rate (Critical)
    - Each alert includes dashboard deep-link annotation and minimum 2 notification channels
    - _Requirements: 7.1, 7.2, 7.3, 7.5, 7.6_

  - [x] 9.3 Create SLO Terraform configuration
    - Write `grafana/terraform/slos.tf` — checkout service 99.9% availability SLO
    - SLI query: success ratio based on `http_requests_total` for checkout service
    - Windows: 5m (alerting), 1h (short), 30d (compliance)
    - _Requirements: 7.4_

  - [x] 9.4 Create dashboard provisioning Terraform configuration
    - Write `grafana/terraform/dashboards.tf` — provisions all 6 dashboards from JSON files into "Ensemble Demo" folder
    - Each dashboard tagged with `["ensemble", "demo", <type>]`
    - _Requirements: 5.6, 6.7_

  - [ ]* 9.5 Write property tests for Grafana Cloud config (Properties 12, 15)
    - **Property 12: Configuration-as-code coverage** — verify every Grafana resource (dashboard, alert, SLO, notification channel) has a corresponding Terraform definition
    - **Property 15: Alert configuration completeness** — verify each alert rule has >= 2 notification channels and a dashboard deep-link annotation
    - **Validates: Requirements 5.6, 6.7, 7.5, 7.6**

- [x] 10. Phase 3 — Dashboard JSON definitions
  - [x] 10.1 Create executive overview dashboard
    - Write `grafana/dashboards/executive-overview.json` — panels: total RPS, error rate %, p50/p95/p99 latency, service health grid
    - Data source: Mimir
    - _Requirements: 6.1_

  - [x] 10.2 Create service RED metrics dashboard
    - Write `grafana/dashboards/service-red-metrics.json` — per-service panels: Rate (req/s), Errors (error count/rate), Duration (latency distribution)
    - Covers all 6 services with template variable for service selection
    - Data source: Mimir
    - _Requirements: 6.2_

  - [x] 10.3 Create infrastructure dashboard
    - Write `grafana/dashboards/infrastructure.json` — panels: node CPU/memory, pod restarts, HPA scaling, disk I/O, cluster capacity
    - Data source: Mimir
    - _Requirements: 6.3_

  - [x] 10.4 Create Black Friday simulation dashboard
    - Write `grafana/dashboards/black-friday-sim.json` — panels: traffic ramp graph, auto-scale events, error spike correlation, degradation indicators
    - Data sources: Mimir + Loki
    - _Requirements: 6.4_

  - [x] 10.5 Create log exploration dashboard
    - Write `grafana/dashboards/log-exploration.json` — pre-configured Loki queries: error logs, slow requests, payment failures
    - Data source: Loki
    - _Requirements: 6.5_

  - [x] 10.6 Create distributed tracing dashboard
    - Write `grafana/dashboards/distributed-tracing.json` — service map, trace search, span waterfall, error trace examples
    - Data source: Tempo
    - _Requirements: 6.6_

  - [ ]* 10.7 Write property tests for dashboards (Properties 13, 14)
    - **Property 13: Executive dashboard panel completeness** — verify executive overview contains panels for platform health, error rate %, and latency percentiles (p50, p95, p99)
    - **Property 14: Per-service RED dashboard coverage** — verify service dashboard contains Rate, Errors, Duration panels for each service
    - **Validates: Requirements 6.1, 6.2**

- [x] 11. Checkpoint — Grafana Cloud integration complete
  - Ensure Alloy config, Terraform files, all 6 dashboards, alerts, SLOs, and notification channels are in place. Ensure all tests pass, ask the user if questions arise.

- [x] 12. Phase 3 — Presentation kit
  - [x] 12.1 Create demo script and proposed architecture
    - Write `docs/presentation/demo-script.md` — logical flow: current state problems → proposed architecture → live demo walkthrough → ROI summary; include exact Grafana Cloud navigation steps for every referenced dashboard/feature
    - Write `docs/presentation/proposed-architecture.md` — Mermaid diagram showing Grafana Cloud solution overlaid on Ensemble's infrastructure
    - _Requirements: 8.1, 8.2, 8.7_

  - [x] 12.2 Create product mapping and migration roadmap
    - Write `docs/presentation/product-mapping.md` — map each Grafana product (Mimir, Loki, Tempo, Alloy, OnCall, SLO) to specific Ensemble pain points
    - Write `docs/presentation/migration-roadmap.md` — phased adoption plan from current tooling (InfluxDB, Splunk, New Relic) to Grafana Cloud
    - _Requirements: 8.3, 8.4_

  - [x] 12.3 Create cost comparison and runbook template
    - Write `docs/presentation/cost-comparison.md` — framework contrasting current multi-tool costs vs consolidated Grafana Cloud pricing
    - Write `docs/presentation/runbook-template.md` — incident response runbook demonstrating Grafana Cloud improvements over fragmented tooling
    - _Requirements: 8.5, 8.6_

  - [ ]* 12.4 Write property tests for presentation materials (Properties 16, 17)
    - **Property 16: Grafana product-to-pain-point mapping** — verify each Grafana product (Mimir, Loki, Tempo, Alloy, OnCall, SLO) has at least one pain point mapping
    - **Property 17: Demo script navigation completeness** — verify every dashboard/feature referenced in the demo script includes exact navigation steps
    - **Validates: Requirements 8.3, 8.7**

- [x] 13. Deployment resilience and integration wiring
  - [x] 13.1 Implement retry logic and graceful failure handling in setup.sh
    - Wire setup.sh to call Terraform, Helm, and Grafana provisioning in sequence
    - Implement 3-retry with exponential backoff (5s, 15s, 45s) for recoverable errors
    - Log failed services and continue deploying remaining services
    - Fail fast on missing credentials with clear remediation message
    - Exit codes: 0 = success, 1 = partial failure, 2 = critical failure
    - _Requirements: 4.6, 9.4_

  - [ ]* 13.2 Write property test for deployment resilience (Property 18)
    - **Property 18: Deployment resilience**
    - Verify retry behavior (up to 3 retries) and graceful continuation when individual services fail
    - **Validates: Requirements 4.6, 9.4**

  - [ ]* 13.3 Write unit tests for end-to-end wiring
    - Verify Makefile `all` target calls setup.sh
    - Verify Makefile `destroy` target calls teardown.sh
    - Verify validate.sh checks service health, Alloy status, and dashboard accessibility
    - _Requirements: 9.1, 9.5_

- [x] 14. Final checkpoint — Full project validation
  - Ensure all tests pass, ask the user if questions arise. Verify: all 3 discovery docs exist, all 6 services have Dockerfiles, Helm chart renders, all 6 dashboard JSONs are valid, Terraform configs are syntactically correct, all 19 property tests pass, Makefile has all required targets, no hardcoded secrets in any file.

## Notes

- Tasks marked with `*` are optional and can be skipped for faster MVP
- Each task references specific requirements for traceability
- Property tests use Python (Hypothesis) with `@settings(max_examples=100)`
- Go is used for mock services; Python for validation/testing logic
- Checkpoints at tasks 3, 7, 11, and 14 ensure incremental validation
- All secrets via environment variables — never hardcoded (Property 19 enforced throughout)
