# Ensemble — Proposed Grafana Cloud Architecture

> **Document Purpose**: Visual and textual representation of the proposed Grafana Cloud observability solution overlaid on Ensemble's existing multi-cloud infrastructure. This diagram is a core presentation artifact for the 90-minute Observability Architect interview.

---

## Architecture Diagram

```mermaid
graph TB
    subgraph "Ensemble Infrastructure"
        subgraph "AKS Primary Cluster (aks-primary)"
            FE_AKS[Web Frontend<br/>:8080]
            AG_AKS[API Gateway<br/>:8081]
            PC_AKS[Product Catalog<br/>:8082]
            CC_AKS[Cart / Checkout<br/>:8083]
            PS_AKS[Payment Service<br/>:8084]
            DB_AKS[(PostgreSQL<br/>:5432)]
            ALLOY_AKS[Grafana Alloy<br/>DaemonSet]
        end

        subgraph "AWS Secondary (aws-secondary)"
            FE_AWS[Web Frontend<br/>Replica :8080]
            AG_AWS[API Gateway<br/>Replica :8081]
            ALLOY_AWS[Grafana Alloy<br/>DaemonSet]
        end

        subgraph "Edge Layer"
            CDN[CDN / WAF<br/>Static Assets]
            LB[Load Balancer<br/>Ingress Controller]
        end

        subgraph "Load Generation"
            K6[k6 Load Tests<br/>normal / peak / degraded]
        end
    end

    subgraph "Grafana Cloud"
        subgraph "Data Backends"
            MIMIR[Grafana Cloud Mimir<br/>Metrics Store]
            LOKI[Grafana Cloud Loki<br/>Log Aggregation]
            TEMPO[Grafana Cloud Tempo<br/>Trace Store]
        end

        subgraph "Dashboard Suite"
            D1[Executive Overview]
            D2[Service RED Metrics]
            D3[Infrastructure]
            D4[Black Friday Simulation]
            D5[Log Exploration]
            D6[Distributed Tracing]
        end

        subgraph "Alerting & Reliability"
            ALERT[Grafana Alerting<br/>5 Alert Rules]
            SLO[Grafana Cloud SLO<br/>Checkout 99.9%]
            ONCALL[Grafana OnCall<br/>Escalation]
        end

        subgraph "Notifications"
            SLACK[Slack Webhook]
            PD[PagerDuty]
        end
    end

    subgraph "Replaced Tools (Decommissioned)"
        INFLUX[InfluxDB + Telegraf<br/>❌ Replaced by Mimir]
        SPLUNK[Splunk<br/>❌ Replaced by Loki]
        NR[New Relic<br/>❌ Replaced by Tempo]
    end

    %% Traffic flow
    CDN --> LB
    LB --> FE_AKS
    LB --> FE_AWS
    FE_AKS --> AG_AKS
    FE_AWS --> AG_AWS
    AG_AKS --> PC_AKS
    AG_AKS --> CC_AKS
    PC_AKS --> DB_AKS
    CC_AKS --> PS_AKS
    CC_AKS --> DB_AKS
    K6 --> FE_AKS

    %% Alloy collection — AKS
    FE_AKS -.->|metrics + logs + traces| ALLOY_AKS
    AG_AKS -.->|metrics + logs + traces| ALLOY_AKS
    PC_AKS -.->|metrics + logs + traces| ALLOY_AKS
    CC_AKS -.->|metrics + logs + traces| ALLOY_AKS
    PS_AKS -.->|metrics + logs + traces| ALLOY_AKS
    DB_AKS -.->|metrics + logs| ALLOY_AKS

    %% Alloy collection — AWS
    FE_AWS -.->|metrics + logs + traces| ALLOY_AWS
    AG_AWS -.->|metrics + logs + traces| ALLOY_AWS

    %% Alloy → Grafana Cloud backends
    ALLOY_AKS ==>|Prometheus remote_write| MIMIR
    ALLOY_AKS ==>|Loki push| LOKI
    ALLOY_AKS ==>|OTLP export| TEMPO
    ALLOY_AWS ==>|Prometheus remote_write| MIMIR
    ALLOY_AWS ==>|Loki push| LOKI
    ALLOY_AWS ==>|OTLP export| TEMPO

    %% Backends → Dashboards
    MIMIR --> D1
    MIMIR --> D2
    MIMIR --> D3
    MIMIR --> D4
    LOKI --> D4
    LOKI --> D5
    TEMPO --> D6

    %% Alerting
    MIMIR --> ALERT
    ALERT --> SLO
    ALERT --> ONCALL
    ONCALL --> SLACK
    ONCALL --> PD

    %% Replacement arrows
    MIMIR -.->|replaces| INFLUX
    LOKI -.->|replaces| SPLUNK
    TEMPO -.->|replaces| NR
```

---

## Architecture Layers

### Layer 1: Ensemble Infrastructure (Existing)

Ensemble's e-commerce platform runs on a multi-cloud Kubernetes topology:

| Component | Environment | Role |
|---|---|---|
| Web Frontend | AKS primary + AWS secondary | Customer-facing storefront, proxies to API Gateway |
| API Gateway | AKS primary + AWS secondary | Request routing, authentication, rate limiting |
| Product Catalog | AKS primary | Product search, inventory reads |
| Cart / Checkout | AKS primary | Cart management, order placement, checkout orchestration |
| Payment Service | AKS primary | Payment processing, external gateway integration |
| PostgreSQL | AKS primary | Persistent storage for products, orders, users |
| CDN / WAF | Edge | Static asset delivery, DDoS mitigation |
| Load Balancer | Edge | Ingress controller, traffic distribution |

### Layer 2: Grafana Alloy (Collection)

Grafana Alloy deploys as a DaemonSet on both clusters, replacing three separate agents:

| Replaced Agent | Alloy Capability | Protocol |
|---|---|---|
| Telegraf (InfluxDB) | Prometheus scrape → remote_write to Mimir | Prometheus |
| Splunk Universal Forwarder | Kubernetes log collection → push to Loki | Loki push API |
| New Relic Agent | OTLP receiver → export to Tempo | OpenTelemetry (gRPC :4317, HTTP :4318) |

**Key features**:
- Auto-discovers pods via Kubernetes service discovery (`grafana.com/scrape: "true"` annotation)
- Injects consistent labels on all telemetry: `cluster`, `namespace`, `service`, `environment`
- Identical configuration on AKS primary and AWS secondary — no coverage drift
- Single config file: `grafana/alloy/config.alloy`

### Layer 3: Grafana Cloud Backends (Storage & Query)

| Backend | Data Type | Replaces | Key Advantage |
|---|---|---|---|
| **Mimir** | Metrics (Prometheus format) | InfluxDB | Unified infra + application metrics; PromQL query language; horizontal scalability |
| **Loki** | Logs (structured JSON) | Splunk | Native trace ID correlation; no ingestion lag at peak volume; LogQL |
| **Tempo** | Traces (OpenTelemetry) | New Relic | Vendor-neutral (OTel standard); service maps; native log correlation |

**Cross-signal correlation** — the critical capability that was missing:
- Mimir metrics contain **exemplars** linking to Tempo trace IDs
- Loki log lines contain **traceID** fields linking to Tempo spans
- Tempo spans link back to **Loki logs** for the same trace
- Grafana Explore enables one-click pivots: metric → log → trace → log

### Layer 4: Dashboard Suite (Visualization)

Six dashboards provisioned via Terraform into the "Ensemble Demo" folder:

| Dashboard | UID | Data Sources | Purpose |
|---|---|---|---|
| Executive Overview | `executive-overview` | Mimir | Platform health, error rate %, p50/p95/p99 latency |
| Service RED Metrics | `service-red-metrics` | Mimir | Per-service Rate, Errors, Duration |
| Infrastructure | `infrastructure` | Mimir | Node CPU/memory, pod restarts, HPA, cluster capacity |
| Black Friday Simulation | `black-friday-sim` | Mimir + Loki | Traffic surge, auto-scaling, error correlation |
| Log Exploration | `log-exploration` | Loki | Error logs, slow requests, payment failures |
| Distributed Tracing | `distributed-tracing` | Tempo | Service map, trace search, span waterfall |

### Layer 5: Alerting & Reliability (Proactive Monitoring)

| Component | Configuration | Purpose |
|---|---|---|
| **Grafana Alerting** | 5 alert rules in `grafana/terraform/alerts.tf` | Unified rules across Mimir data — error rate, latency, CPU, memory, SLO burn |
| **Grafana Cloud SLO** | Checkout 99.9% in `grafana/terraform/slos.tf` | Error budget tracking, multi-window burn-rate alerting (5m fast, 1h slow) |
| **Grafana OnCall** | Slack + PagerDuty in `grafana/terraform/notification.tf` | Unified escalation — every alert reaches ≥ 2 channels |

### Layer 6: Replaced Tools

| Tool | Current Role | Replacement | Migration Path |
|---|---|---|---|
| **InfluxDB** + Telegraf | Infrastructure metrics | Mimir + Alloy Prometheus scrape | Parallel run → validate metric parity → decommission |
| **Splunk** | Log aggregation | Loki + Alloy log collection | Dual-ship logs → validate query parity → decommission |
| **New Relic** | APM / traces | Tempo + OTel SDK + Alloy OTLP | Instrument with OTel → validate trace coverage → remove NR agents |

---

## Data Flow Summary

```
Services (Go + OTel SDK)
    │
    ├── /metrics endpoint ──→ Alloy (Prometheus scrape) ──→ Mimir
    ├── stdout JSON logs ───→ Alloy (K8s log collection) ──→ Loki
    └── OTLP traces ────────→ Alloy (OTLP receiver) ──────→ Tempo
                                                              │
                                                              ▼
                                                    Grafana Cloud UI
                                                    ├── Dashboards (6)
                                                    ├── Alerting (5 rules)
                                                    ├── SLO (checkout 99.9%)
                                                    └── OnCall (Slack + PagerDuty)
```

---

## Key Design Decisions

| Decision | Rationale |
|---|---|
| **Single Alloy DaemonSet per cluster** | Consistent collection across all pods; auto-discovery eliminates per-service agent config |
| **Namespace separation for multi-cloud** | Avoids cost of two real clusters while demonstrating multi-cloud labeling and filtering |
| **OpenTelemetry for traces** | Vendor-neutral standard; avoids New Relic lock-in; native Tempo integration |
| **Prometheus metrics format** | Industry standard; compatible with Mimir; rich ecosystem of exporters and dashboards |
| **Terraform for all Grafana resources** | Reproducible, auditable, version-controlled; single `terraform apply` provisions everything |
| **Dashboard JSON exports** | Portable, diffable, importable; enables code review for dashboard changes |

---

*Document generated as part of the Ensemble Observability Architect engagement preparation. Validates: Requirements 8.1, 8.2.*
