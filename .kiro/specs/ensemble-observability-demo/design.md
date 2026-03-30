# Design Document: Ensemble Observability Demo

## Overview

This design describes a 3-phase project that prepares a complete Grafana Cloud observability demo for a 90-minute Observability Architect interview. The mock company "Ensemble" is a large clothing retailer that suffered a high-profile Black Friday outage due to fragmented monitoring (InfluxDB, Splunk, New Relic).

The system produces:
1. **Discovery artifacts** — architecture docs, discovery questions, gap analysis
2. **Mock environment** — Kubernetes-based e-commerce simulation on AKS (primary) + AWS (secondary)
3. **Grafana Cloud solution** — instrumentation, dashboards, alerting, SLOs, and presentation materials

All artifacts are code-driven, version-controlled, and reproducible from a single entry point.

## Architecture

### High-Level System Architecture

```mermaid
graph TB
    subgraph "Phase 1: Discovery"
        AM[Architecture Mapper]
        QG[Question Generator]
        DE[Discovery Engine / Gap Analysis]
    end

    subgraph "Phase 2: Mock Environment"
        TF[Terraform Modules]
        HELM[Helm Charts]
        K8S[K8s Manifests]
        LG[Load Generator]

        subgraph "AKS Primary Cluster"
            WF[Web Frontend]
            AG[API Gateway]
            PC[Product Catalog]
            CC[Cart/Checkout]
            PS[Payment Service]
            DB[(Database)]
        end

        subgraph "AWS Secondary (Namespace)"
            WF2[Web Frontend Replica]
            AG2[API Gateway Replica]
        end
    end

    subgraph "Phase 3: Grafana Cloud"
        ALLOY[Grafana Alloy Collector]
        MIMIR[Grafana Cloud Mimir - Metrics]
        LOKI[Grafana Cloud Loki - Logs]
        TEMPO[Grafana Cloud Tempo - Traces]
        DASH[Dashboard Suite]
        ALERT[Alert Rules + SLOs]
        ONCALL[Grafana OnCall]
        PRES[Presentation Kit]
    end

    TF --> |provisions| AKS Primary Cluster
    TF --> |provisions| AWS Secondary
    HELM --> |deploys| AKS Primary Cluster
    K8S --> |deploys| AWS Secondary
    LG --> |traffic| WF
    LG --> |traffic| WF2

    WF --> AG --> PC
    AG --> CC --> PS
    CC --> DB
    PC --> DB

    ALLOY --> |scrape/collect| AKS Primary Cluster
    ALLOY --> |scrape/collect| AWS Secondary
    ALLOY --> MIMIR
    ALLOY --> LOKI
    ALLOY --> TEMPO

    MIMIR --> DASH
    LOKI --> DASH
    TEMPO --> DASH
    MIMIR --> ALERT
    ALERT --> ONCALL

    AM --> PRES
    QG --> PRES
    DE --> PRES
    DASH --> PRES
```

### Design Decisions

| Decision | Choice | Rationale |
|---|---|---|
| Primary IaC tool | Terraform + Helm | Industry standard for K8s infra; Grafana has a mature Terraform provider |
| Telemetry collector | Grafana Alloy | Native Grafana stack integration; replaces legacy Grafana Agent; supports OTLP |
| Multi-cloud simulation | Namespace separation on single cluster | Avoids cost of two real clusters while demonstrating multi-cloud labeling |
| Service implementation | Lightweight containers (Go/Python stubs) | Minimal code, fast build, realistic telemetry generation |
| Load generation | k6 or Locust | k6 is Grafana-native; Locust is Python-friendly; both support scripted scenarios |
| Dashboard provisioning | Terraform Grafana provider + JSON exports | Reproducible, version-controlled, importable |
| Discovery docs format | Markdown | Portable, version-controlled, renderable in any context |


## Components and Interfaces

### Phase 1 Components

#### Architecture Mapper
- **Input**: Known facts about Ensemble (from requirements context)
- **Output**: `docs/discovery/current-architecture.md` containing:
  - Infrastructure tier descriptions (web, app, data, CDN/edge)
  - Current monitoring tool inventory with coverage mapping
  - Mermaid architecture diagram
  - Observability blind spots list (minimum 5)
  - Assumptions section clearly separated from facts
- **Format**: Markdown with embedded Mermaid

#### Question Generator
- **Input**: Domain categories, known pain points, MELT pillars
- **Output**: `docs/discovery/discovery-questions.md` containing:
  - Questions organized by domain (8+ domains)
  - Priority ordering within each domain
  - Follow-up questions per primary question
  - Black Friday-specific questions
  - MELT pillar tags per question
  - Pain point annotations
- **Format**: Markdown with structured tagging

#### Discovery Engine (Gap Analysis)
- **Input**: Current tooling inventory, MELT best practices framework
- **Output**: `docs/discovery/gap-analysis.md` containing:
  - MELT pillar coverage assessment
  - Tool overlap and fragmentation analysis
  - Incident impact assessment (Black Friday lens)
  - Severity-rated gaps (Critical/High/Medium/Low)
  - Correlation matrix (tools × observability domains)
- **Format**: Markdown with tables

### Phase 2 Components

#### Infrastructure Provisioning

```
infra/
├── terraform/
│   ├── main.tf              # Root module
│   ├── variables.tf         # Input variables (no hardcoded secrets)
│   ├── outputs.tf           # Cluster endpoints, credentials refs
│   ├── providers.tf         # AzureRM, AWS, Kubernetes, Helm providers
│   └── modules/
│       ├── aks/             # AKS cluster provisioning
│       └── aws-eks/         # AWS EKS or namespace simulation
├── helm/
│   └── ensemble-services/
│       ├── Chart.yaml
│       ├── values.yaml      # Default values
│       ├── values-aks.yaml  # AKS overrides
│       ├── values-aws.yaml  # AWS overrides
│       └── templates/
│           ├── frontend.yaml
│           ├── api-gateway.yaml
│           ├── product-catalog.yaml
│           ├── cart-checkout.yaml
│           ├── payment.yaml
│           └── database.yaml
└── k8s/
    ├── namespaces.yaml      # aks-primary, aws-secondary namespaces
    └── network-policies.yaml
```

#### Mock Services

Each service is a lightweight container that:
- Exposes HTTP endpoints matching its role
- Emits OpenTelemetry traces (via OTLP)
- Writes structured JSON logs to stdout
- Exposes Prometheus metrics on `/metrics`
- Introduces configurable latency/error injection for demo scenarios

| Service | Port | Key Endpoints | Downstream Dependencies |
|---|---|---|---|
| Web Frontend | 8080 | `GET /`, `GET /products`, `GET /cart` | API Gateway |
| API Gateway | 8081 | `GET /api/v1/*`, routing/auth | Product Catalog, Cart/Checkout |
| Product Catalog | 8082 | `GET /products`, `GET /products/{id}` | Database |
| Cart/Checkout | 8083 | `POST /cart`, `POST /checkout` | Payment, Database |
| Payment Service | 8084 | `POST /pay`, `POST /refund` | External (simulated) |
| Database | 5432 | PostgreSQL protocol | None (data store) |

#### Load Generator

- **Tool**: k6 (preferred, Grafana-native) with Locust as fallback
- **Scenarios**:
  - `normal`: Steady-state traffic (~50 RPS)
  - `peak`: Black Friday surge (~500 RPS ramp)
  - `degraded`: Inject 5xx errors + latency spikes on payment service
- **Output**: Traffic against Web Frontend, metrics to Grafana Cloud via Alloy
- **Config**: `load-tests/` directory with scenario scripts

### Phase 3 Components

#### Grafana Alloy Configuration

```
grafana/
├── alloy/
│   └── config.alloy         # Alloy pipeline config
├── terraform/
│   ├── grafana-cloud.tf     # Grafana Cloud stack provisioning
│   ├── dashboards.tf        # Dashboard provisioning
│   ├── alerts.tf            # Alert rule provisioning
│   ├── slos.tf              # SLO definitions
│   └── notification.tf      # Notification channels
└── dashboards/
    ├── executive-overview.json
    ├── service-red-metrics.json
    ├── infrastructure.json
    ├── black-friday-sim.json
    ├── log-exploration.json
    └── distributed-tracing.json
```

Alloy pipeline:
1. **Discovery**: Kubernetes service discovery (auto-detect pods with annotation `grafana.com/scrape: "true"`)
2. **Metrics**: Prometheus scrape → remote_write to Mimir
3. **Logs**: Kubernetes log collection → Loki push
4. **Traces**: OTLP receiver → Tempo push
5. **Labels**: Inject `cluster`, `namespace`, `service`, `environment` labels

#### Dashboard Suite

| Dashboard | Data Source | Key Panels |
|---|---|---|
| Executive Overview | Mimir | Total RPS, error rate %, p50/p95/p99 latency, service health grid |
| Service RED Metrics | Mimir | Per-service rate, errors, duration; comparison across services |
| Infrastructure | Mimir | Node CPU/memory, pod restarts, HPA scaling, disk I/O |
| Black Friday Sim | Mimir + Loki | Traffic ramp graph, auto-scale events, error spike correlation |
| Log Exploration | Loki | Pre-built queries: error logs, slow requests, payment failures |
| Distributed Tracing | Tempo | Service map, trace search, span waterfall, error trace examples |

#### Alert Rules

| Alert | Condition | Severity | Dashboard Link |
|---|---|---|---|
| High Error Rate | `rate(http_requests_total{status=~"5.."}[5m]) / rate(http_requests_total[5m]) > 0.01` | Critical | Service RED |
| Latency Degradation | `histogram_quantile(0.99, rate(http_request_duration_seconds_bucket[5m])) > 2 * baseline` | Warning | Service RED |
| CPU Saturation | `node_cpu_utilization > 0.80` | Warning | Infrastructure |
| Memory Saturation | `node_memory_utilization > 0.80` | Warning | Infrastructure |
| Checkout SLO Burn | Error budget burn rate exceeding threshold | Critical | Executive Overview |

#### SLO Definition

- **Target**: Checkout service 99.9% availability
- **SLI**: `1 - (rate(http_requests_total{service="checkout",status=~"5.."}[window]) / rate(http_requests_total{service="checkout"}[window]))`
- **Windows**: 5m (alerting), 1h (short), 30d (compliance)
- **Error budget**: 0.1% = ~43 minutes/month downtime

#### Notification Channels

| Channel | Type | Purpose |
|---|---|---|
| Slack Webhook | `slack` | Real-time alert notifications (demo) |
| PagerDuty | `pagerduty` | Escalation path demonstration |

### Phase 1 → Phase 3 Interface: Presentation Kit

```
docs/presentation/
├── demo-script.md           # Step-by-step demo flow with navigation instructions
├── proposed-architecture.md # Mermaid diagram: Grafana Cloud overlaid on Ensemble infra
├── product-mapping.md       # Grafana product → Ensemble pain point mapping
├── migration-roadmap.md     # Phased adoption plan (current → Grafana Cloud)
├── cost-comparison.md       # Multi-tool vs consolidated Grafana pricing framework
└── runbook-template.md      # Incident response runbook using Grafana Cloud
```


## Data Models

### Discovery Document Models

```yaml
# Architecture Document Structure
architecture_document:
  metadata:
    generated_at: ISO8601 timestamp
    version: semver string
  infrastructure_tiers:
    - name: string          # e.g., "Web Tier"
      components: string[]  # e.g., ["CDN", "Load Balancer", "Web Servers"]
      description: string
  monitoring_tools:
    - name: string          # e.g., "InfluxDB"
      role: string          # e.g., "Infrastructure metrics"
      coverage: string[]    # MELT pillars covered
      gaps: string[]        # Known limitations
  blind_spots:
    - id: string
      description: string
      impact: string
      related_tools: string[]
  assumptions:
    - statement: string
      confidence: "high" | "medium" | "low"
      basis: string         # Why this assumption was made
```

```yaml
# Discovery Question Structure
discovery_question:
  id: string                # e.g., "monitoring-1"
  domain: string            # e.g., "current_monitoring_stack"
  priority: integer         # 1 = highest
  question: string
  follow_ups: string[]
  melt_pillar: "Metrics" | "Logs" | "Traces" | "Events"
  pain_point_context: string | null  # Annotation if related to known pain point
  black_friday_related: boolean
```

```yaml
# Gap Analysis Structure
gap_entry:
  id: string
  melt_pillar: "Metrics" | "Logs" | "Traces" | "Events"
  description: string
  current_coverage: string  # Which tool(s) partially cover this
  severity: "Critical" | "High" | "Medium" | "Low"
  business_impact: string
  grafana_solution: string  # How Grafana Cloud addresses this gap

correlation_matrix:
  rows: string[]            # Tool names
  columns: string[]         # Observability domains
  cells: boolean[][]        # Coverage true/false
```

### Mock Environment Models

```yaml
# Service Definition (Helm values)
service:
  name: string
  image: string
  replicas: integer
  port: integer
  env:
    OTEL_EXPORTER_OTLP_ENDPOINT: string
    OTEL_SERVICE_NAME: string
    ERROR_RATE: float       # 0.0 - 1.0, injected error probability
    LATENCY_MS: integer     # Additional latency injection
  resources:
    requests:
      cpu: string
      memory: string
    limits:
      cpu: string
      memory: string
  labels:
    app: string
    tier: string            # "frontend" | "backend" | "data"
    cluster: string         # "aks-primary" | "aws-secondary"
  annotations:
    grafana.com/scrape: "true"
    grafana.com/port: string
```

```yaml
# Load Test Scenario
load_scenario:
  name: string              # "normal" | "peak" | "degraded"
  duration: string          # e.g., "10m"
  stages:
    - duration: string
      target_rps: integer
  error_injection:
    service: string | null
    error_rate: float
    latency_ms: integer
```

### Grafana Cloud Models

```yaml
# Dashboard Definition (Terraform)
dashboard:
  title: string
  uid: string               # Stable identifier for deep-linking
  folder: string            # "Ensemble Demo"
  json_content: string      # Full Grafana dashboard JSON
  tags: string[]            # ["ensemble", "demo", dashboard_type]

# Alert Rule (Terraform)
alert_rule:
  name: string
  folder: string
  condition: string         # PromQL expression
  for_duration: string      # e.g., "5m"
  severity: "critical" | "warning" | "info"
  annotations:
    summary: string
    dashboard_url: string   # Deep-link to relevant dashboard
    runbook_url: string

# SLO Definition
slo:
  name: string
  description: string
  service: string
  sli_query: string         # PromQL for success ratio
  target: float             # e.g., 0.999
  windows:
    - type: "alerting" | "short" | "compliance"
      duration: string
```

### Environment Configuration Model

```yaml
# env.yaml or .env structure (no hardcoded secrets)
environment:
  GRAFANA_CLOUD_API_KEY: string     # From env var
  GRAFANA_CLOUD_STACK_SLUG: string
  GRAFANA_CLOUD_ORG_ID: string
  AKS_RESOURCE_GROUP: string
  AKS_CLUSTER_NAME: string
  AWS_REGION: string
  SLACK_WEBHOOK_URL: string
  PAGERDUTY_INTEGRATION_KEY: string
```

### Project Directory Structure

```
ensemble-observability-demo/
├── Makefile                          # Single entry point: make all, make destroy
├── README.md                         # Prerequisites, setup, usage
├── .env.example                      # Template for required env vars
├── docs/
│   ├── discovery/
│   │   ├── current-architecture.md
│   │   ├── discovery-questions.md
│   │   └── gap-analysis.md
│   └── presentation/
│       ├── demo-script.md
│       ├── proposed-architecture.md
│       ├── product-mapping.md
│       ├── migration-roadmap.md
│       ├── cost-comparison.md
│       └── runbook-template.md
├── infra/
│   ├── terraform/
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   ├── outputs.tf
│   │   ├── providers.tf
│   │   └── modules/
│   │       ├── aks/
│   │       └── aws/
│   ├── helm/
│   │   └── ensemble-services/
│   │       ├── Chart.yaml
│   │       ├── values.yaml
│   │       ├── values-aks.yaml
│   │       ├── values-aws.yaml
│   │       └── templates/
│   └── k8s/
│       ├── namespaces.yaml
│       └── network-policies.yaml
├── services/
│   ├── frontend/
│   │   ├── Dockerfile
│   │   └── main.go (or main.py)
│   ├── api-gateway/
│   ├── product-catalog/
│   ├── cart-checkout/
│   ├── payment/
│   └── shared/
│       └── otel-init/              # Shared OTel initialization
├── grafana/
│   ├── alloy/
│   │   └── config.alloy
│   ├── terraform/
│   │   ├── grafana-cloud.tf
│   │   ├── dashboards.tf
│   │   ├── alerts.tf
│   │   ├── slos.tf
│   │   └── notification.tf
│   └── dashboards/
│       ├── executive-overview.json
│       ├── service-red-metrics.json
│       ├── infrastructure.json
│       ├── black-friday-sim.json
│       ├── log-exploration.json
│       └── distributed-tracing.json
├── load-tests/
│   ├── normal.js                   # k6 script
│   ├── peak.js
│   └── degraded.js
└── scripts/
    ├── setup.sh                    # Full provisioning orchestrator
    ├── teardown.sh                 # Resource cleanup
    └── validate.sh                 # Post-deploy health checks
```


## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system — essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

### Property 1: Architecture document completeness

*For any* set of known infrastructure facts and monitoring tools provided as input, the generated architecture document shall contain a description for every infrastructure tier (web, application, data, CDN/edge) and an entry for every known monitoring tool (InfluxDB, Splunk, New Relic) with its role and at least one identified coverage gap.

**Validates: Requirements 1.1, 1.2**

### Property 2: Observability blind spots minimum count

*For any* generated architecture document, the blind spots list shall contain at least five distinct entries, each with a description and impact assessment.

**Validates: Requirements 1.4**

### Property 3: Question structural completeness

*For any* generated discovery question, it shall have a valid domain tag from the required set (minimum 8 distinct domains across all questions) and a valid MELT pillar tag (one of: Metrics, Logs, Traces, Events).

**Validates: Requirements 2.1, 2.5**

### Property 4: Question priority ordering

*For any* domain in the generated question set, the questions within that domain shall be ordered by priority value in non-decreasing order (highest-value questions first).

**Validates: Requirements 2.2**

### Property 5: Follow-up question coverage

*For any* primary question in the generated question set, it shall have at least one associated follow-up question.

**Validates: Requirements 2.3**

### Property 6: Gap analysis completeness

*For any* generated gap analysis, every gap entry shall have a severity rating from the valid set (Critical, High, Medium, Low), and the complete gap analysis shall contain entries covering all four MELT pillars.

**Validates: Requirements 3.1, 3.4**

### Property 7: Service tier coverage

*For any* deployment of the mock environment, the number of distinct deployed service tiers shall be at least six (web frontend, API gateway, product catalog, cart/checkout, payment, database).

**Validates: Requirements 4.2**

### Property 8: Multi-cloud topology labeling

*For any* Kubernetes resource deployed in the mock environment, it shall carry a cluster label indicating its topology assignment (e.g., `aks-primary` or `aws-secondary`), and resources shall be separated by namespace or label accordingly.

**Validates: Requirements 4.7**

### Property 9: Traffic scenario coverage

*For any* load test configuration, it shall define at least three distinct scenario types (normal, peak, degraded) with appropriate RPS targets and duration settings.

**Validates: Requirements 4.3**

### Property 10: MELT telemetry emission

*For any* service in the mock environment, it shall be configured to emit telemetry across all applicable MELT pillars — Prometheus metrics on `/metrics`, structured JSON logs to stdout, and OpenTelemetry traces via OTLP.

**Validates: Requirements 4.4**

### Property 11: Telemetry pipeline correctness

*For any* telemetry data emitted by a mock environment service, the Alloy pipeline shall route metrics to Mimir, logs to Loki, and traces to Tempo, with proper service labels preserved through the pipeline.

**Validates: Requirements 5.2, 5.3**

### Property 12: Configuration-as-code coverage

*For any* Grafana Cloud resource (dashboard, alert rule, SLO, notification channel), there shall be a corresponding Terraform resource definition or provisioning file in the repository, ensuring the entire Grafana configuration is reproducible from code.

**Validates: Requirements 5.6, 6.7**

### Property 13: Executive dashboard panel completeness

*For any* executive overview dashboard definition, it shall contain panels for overall platform health, aggregate error rate percentage, and latency percentiles (p50, p95, p99).

**Validates: Requirements 6.1**

### Property 14: Per-service RED dashboard coverage

*For any* service defined in the mock environment, the service-level dashboard shall contain panels showing Rate (requests/sec), Errors (error count/rate), and Duration (latency distribution) for that service.

**Validates: Requirements 6.2**

### Property 15: Alert configuration completeness

*For any* alert rule definition, it shall include at least two configured notification channels and an annotation containing a deep-link URL to the relevant investigation dashboard.

**Validates: Requirements 7.5, 7.6**

### Property 16: Grafana product-to-pain-point mapping

*For any* Grafana product in the required set (Mimir, Loki, Tempo, Alloy, OnCall, SLO), the presentation materials shall contain a corresponding entry mapping that product to at least one specific Ensemble pain point.

**Validates: Requirements 8.3**

### Property 17: Demo script navigation completeness

*For any* dashboard or Grafana feature referenced in the demo script, the script shall include exact navigation steps describing how to reach that view in Grafana Cloud.

**Validates: Requirements 8.7**

### Property 18: Deployment resilience

*For any* recoverable error encountered during provisioning, the deployment system shall retry the failed step up to 3 times before reporting failure, and if a single service fails to start, the system shall log the failure and continue deploying remaining services.

**Validates: Requirements 4.6, 9.4**

### Property 19: No hardcoded secrets

*For any* source file in the repository (Terraform, Helm, Kubernetes manifests, scripts, service code), it shall not contain hardcoded credential values; all secrets and API keys shall be referenced via environment variables or external configuration.

**Validates: Requirements 9.6**


## Error Handling

### Phase 1: Discovery Document Generation

| Error Scenario | Handling Strategy |
|---|---|
| Missing or incomplete input facts | Generate document with available data; clearly mark gaps in an "Unknown / Requires Discovery" section |
| Mermaid diagram syntax errors | Validate Mermaid syntax before writing; fall back to text-based topology description if validation fails |
| Duplicate question IDs | Auto-generate unique IDs using `{domain}-{sequence}` pattern; log warning if duplicates detected |

### Phase 2: Mock Environment Provisioning

| Error Scenario | Handling Strategy |
|---|---|
| Terraform apply failure | Retry up to 3 times with exponential backoff (5s, 15s, 45s); log each attempt; fail with actionable error message after exhaustion |
| Helm chart deployment failure | Log the failed service name and error; skip to next service; report summary of failed/succeeded services at end |
| Individual service crash loop | Set `restartPolicy: Always` with backoff; after 5 restarts, log as degraded and continue; do not block other services |
| Missing cloud credentials | Fail fast at script entry point with clear message listing required env vars and how to set them |
| Namespace already exists | Treat as idempotent — apply with `--create-annotation` or `kubectl apply` (no error on existing) |
| Docker image build failure | Log build error with service name; skip service; continue with remaining services |
| Port conflicts | Each service uses a distinct port (8080-8084, 5432); if conflict detected, log and suggest resolution |

### Phase 3: Grafana Cloud Integration

| Error Scenario | Handling Strategy |
|---|---|
| Grafana Cloud API authentication failure | Fail fast with clear message; validate API key format and permissions before proceeding |
| Terraform Grafana provider errors | Retry transient errors (429, 5xx) up to 3 times; fail permanently on 4xx auth/validation errors |
| Dashboard JSON validation failure | Validate JSON schema before Terraform apply; log specific panel errors; skip invalid dashboard, deploy valid ones |
| Alert rule PromQL syntax error | Validate PromQL expressions against Mimir before creating rules; log invalid expressions with suggested fixes |
| Alloy pipeline configuration error | Validate config with `alloy fmt` and `alloy run --check` before deployment; log syntax errors with line numbers |
| Notification channel unreachable | Log warning; create channel config anyway (webhook URL may be valid at demo time); mark as "unverified" in output |
| SLO creation failure | Log error; SLO is non-blocking for other resources; continue with remaining Grafana provisioning |

### Teardown Error Handling

| Error Scenario | Handling Strategy |
|---|---|
| Terraform destroy partial failure | Retry failed resources up to 3 times; log remaining resources that need manual cleanup |
| Orphaned cloud resources | Teardown script runs `terraform state list` post-destroy; report any remaining resources with manual cleanup commands |
| Namespace deletion stuck | Force-delete with `--grace-period=0 --force` after 60s timeout; log if still stuck |

### General Principles

- All errors are logged with timestamp, component name, and actionable context
- Recoverable errors retry up to 3 times (per Requirement 9.4)
- Non-blocking failures (single service, single dashboard) do not halt the overall pipeline
- Blocking failures (missing credentials, cluster unreachable) fail fast with clear remediation steps
- Exit codes: 0 = success, 1 = partial failure (some services degraded), 2 = critical failure (environment unusable)

## Testing Strategy

### Dual Testing Approach

This project uses both unit tests and property-based tests for comprehensive coverage:

- **Unit tests**: Verify specific examples, edge cases, integration points, and error conditions
- **Property-based tests**: Verify universal properties across randomly generated inputs (minimum 100 iterations per property)

These are complementary — unit tests catch concrete bugs with known inputs, property tests verify general correctness across the input space.

### Property-Based Testing Configuration

- **Library**: [Hypothesis](https://hypothesis.readthedocs.io/) (Python) for document generation and validation logic; [fast-check](https://fast-check.dev/) (TypeScript/JavaScript) if any frontend validation exists
- **Minimum iterations**: 100 per property test
- **Tag format**: Each property test must include a comment referencing the design property:
  ```
  # Feature: ensemble-observability-demo, Property {number}: {property_text}
  ```
- **Each correctness property maps to exactly one property-based test**

### Test Categories

#### Property-Based Tests (from Correctness Properties)

| Property | Test Description | Generator Strategy |
|---|---|---|
| P1: Architecture doc completeness | Generate random sets of infra facts and tools; verify output contains all tiers and tools | Random subsets of tier/tool enums |
| P2: Blind spots minimum count | Generate architecture docs; verify >= 5 blind spots | Random tool configurations with varying coverage |
| P3: Question structural completeness | Generate question sets; verify domain count >= 8 and valid MELT tags | Random question generation across domains |
| P4: Question priority ordering | Generate question sets per domain; verify monotonic priority ordering | Random priority assignments within domains |
| P5: Follow-up question coverage | Generate primary questions; verify each has >= 1 follow-up | Random question trees |
| P6: Gap analysis completeness | Generate gap entries; verify valid severity and all MELT pillars covered | Random gap entries with varying severities |
| P7: Service tier coverage | Generate deployment configs; verify >= 6 distinct services | Random service subsets |
| P8: Multi-cloud labeling | Generate K8s resources; verify cluster label present on all | Random resource manifests |
| P9: Traffic scenario coverage | Generate load configs; verify >= 3 scenario types | Random scenario combinations |
| P10: MELT telemetry emission | Generate service configs; verify metrics, logs, traces config present | Random service definitions |
| P11: Telemetry pipeline correctness | Generate telemetry payloads; verify routing to correct backend | Random metric/log/trace payloads |
| P12: Config-as-code coverage | Generate Grafana resources; verify Terraform definition exists for each | Random dashboard/alert/SLO definitions |
| P13: Executive dashboard panels | Generate dashboard JSON; verify health, error rate, latency panels present | Random panel configurations |
| P14: Per-service RED dashboards | Generate service list; verify each has Rate, Errors, Duration panels | Random service names and metric configs |
| P15: Alert config completeness | Generate alert rules; verify >= 2 notification channels and dashboard deep-link | Random alert definitions |
| P16: Product-to-pain-point mapping | Generate product lists; verify each Grafana product has pain point mapping | Enumerate Grafana products |
| P17: Demo script navigation | Generate demo scripts with dashboard refs; verify navigation steps exist for each ref | Random dashboard references |
| P18: Deployment resilience | Simulate failures; verify retry behavior and graceful continuation | Random failure injection points |
| P19: No hardcoded secrets | Generate file contents; verify no credential patterns match | Random file content with secret-like patterns |

#### Unit Tests (Specific Examples and Edge Cases)

| Category | Test Cases |
|---|---|
| Architecture document | Mermaid diagram renders valid syntax; assumptions section exists and is separate from facts (1.3, 1.5) |
| Discovery questions | Black Friday questions exist in output (2.4); pain point annotations present on relevant questions |
| Gap analysis | Correlation matrix has correct dimensions (3.5); tool overlap section identifies InfluxDB/Splunk/New Relic overlaps (3.2) |
| Mock environment | K8s manifests are valid YAML (4.5); Helm chart renders without errors; k6 scripts have valid syntax |
| Grafana integration | Alloy config validates with `alloy fmt` (5.1, 5.4); dashboard JSON is valid Grafana format |
| Dashboards | Infrastructure dashboard has node health, pod utilization, capacity panels (6.3); Black Friday dashboard has surge/scaling/degradation panels (6.4); log view has pre-configured Loki queries (6.5); tracing view shows service map (6.6) |
| Alerting | Error rate alert uses correct PromQL threshold (7.1); latency alert uses 2x baseline condition (7.2); CPU/memory alerts use 80% threshold (7.3); checkout SLO targets 99.9% (7.4) |
| Presentation | Demo script has four required sections (8.1); proposed architecture diagram exists (8.2); migration roadmap has phased steps (8.4); cost comparison framework present (8.5); runbook template exists (8.6) |
| Reproducibility | Makefile exists with `all` and `destroy` targets (9.1); README lists prerequisites (9.2); teardown script exists (9.5) |

#### Integration Tests

| Test | Description |
|---|---|
| End-to-end provisioning | Run `make all` against a test cluster; verify all services running, Alloy collecting, dashboards accessible |
| Teardown completeness | Run `make destroy`; verify no orphaned resources remain |
| Load test execution | Run each k6 scenario; verify metrics appear in Mimir within 60 seconds |
| Alert firing | Trigger degraded scenario; verify alert fires and notification reaches configured channels |

### Test Execution

- Property tests and unit tests run in CI on every commit
- Integration tests run on-demand (require cloud credentials)
- All tests must pass before merging to main branch
- Property tests use `@settings(max_examples=100)` (Hypothesis) or `fc.assert(property, { numRuns: 100 })` (fast-check)

