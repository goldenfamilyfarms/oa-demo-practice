# Ensemble — Architecture Diagrams

## 1. Ensemble Current Architecture (As-Is)

```mermaid
graph TB
    subgraph "Users"
        USER[👤 Customer Browser/Mobile]
    end

    subgraph "Edge Layer"
        CDN[Azure Cloud CDN<br/>Static Assets / TLS / WAF]
    end

    subgraph "Azure — Frontend Tier"
        SF[Store Frontend<br/>Customer-facing Web App]
    end

    subgraph "Azure — Backend Tier"
        EP[Ensemble Platform App<br/>Core Business Logic]
        SHOPIFY[Shopify Bulk API<br/>Product Sync]
        REDIS[Azure Cache for Redis<br/>Session / Cart Cache]
        SQL[(Azure SQL Database<br/>Orders / Users / Inventory)]
        LOGIC[Logic Apps<br/>Workflow Automation]
        JOBS[Cloud Jobs API<br/>Background Processing]
        SEARCH[Search API<br/>Product Search]
        NLP[Cloud Natural Language API<br/>Content Processing]
    end

    subgraph "External"
        PAY[3rd Party Payment Gateway]
    end

    subgraph "Current Monitoring (Siloed)"
        INFLUX[InfluxDB + Telegraf<br/>Infra Metrics Only]
        SPLUNK[Splunk<br/>Logs Only]
        NR[New Relic<br/>APM Traces Only]
    end

    USER --> CDN
    CDN --> SF
    SF --> EP

    EP --> SHOPIFY
    EP --> REDIS
    EP --> SQL
    EP --> LOGIC
    EP --> JOBS
    EP --> SEARCH
    EP --> NLP
    EP --> PAY

    SF -.->|metrics| INFLUX
    EP -.->|metrics| INFLUX
    SQL -.->|metrics| INFLUX

    SF -.->|logs| SPLUNK
    EP -.->|logs| SPLUNK
    JOBS -.->|logs| SPLUNK

    EP -.->|traces| NR
    SF -.->|traces| NR

    style INFLUX fill:#ff6b6b,stroke:#c0392b,color:#fff
    style SPLUNK fill:#ff6b6b,stroke:#c0392b,color:#fff
    style NR fill:#ff6b6b,stroke:#c0392b,color:#fff
```

### Key Problems with Current State

| Problem | Impact |
|---|---|
| InfluxDB, Splunk, New Relic are completely siloed | Cannot correlate metric spike → error log → failing trace |
| No visibility into Redis cache performance | Cache miss storms cascade into SQL overload invisibly |
| No SLO/error budget tracking | Black Friday degradation had no early warning |
| Azure SQL metrics isolated in InfluxDB | Cannot answer "is checkout slow because of app logic or DB saturation?" |
| Shopify Bulk API / Payment Gateway are blind spots | External dependency failures require manual investigation |
| No unified alerting | 3 tools fire alerts independently — noise, duplication, no escalation path |

---

## 2. Proposed Grafana Cloud Architecture (To-Be)

```mermaid
graph TB
    subgraph "Users"
        USER[👤 Customer Browser/Mobile]
    end

    subgraph "Edge Layer"
        CDN[Azure Cloud CDN<br/>Static Assets / TLS / WAF]
        SYNTH[Grafana Synthetic Monitoring<br/>k6 Probes from Global Locations]
    end

    subgraph "Azure — Frontend Tier"
        SF[Store Frontend<br/>+ OTel SDK Instrumented]
    end

    subgraph "Azure — Backend Tier"
        EP[Ensemble Platform App<br/>+ OTel SDK Instrumented]
        SHOPIFY[Shopify Bulk API<br/>External Dependency]
        REDIS[Azure Cache for Redis<br/>+ Redis Exporter]
        SQL[(Azure SQL Database<br/>+ SQL Exporter)]
        LOGIC[Logic Apps<br/>+ Diagnostic Logs]
        JOBS[Cloud Jobs API<br/>+ OTel Instrumented]
        SEARCH[Search API<br/>+ OTel Instrumented]
        NLP[Cloud Natural Language API<br/>External Dependency]
    end

    subgraph "External"
        PAY[3rd Party Payment Gateway<br/>Traced via OTel HTTP Spans]
    end

    subgraph "Collection Layer"
        ALLOY[Grafana Alloy<br/>Single Collector<br/>Metrics + Logs + Traces]
    end

    subgraph "Grafana Cloud (US East — prod-us-east-3)"
        subgraph "Storage Backends"
            MIMIR[Mimir<br/>Metrics Store<br/>PromQL]
            LOKI[Loki<br/>Log Aggregation<br/>LogQL]
            TEMPO[Tempo<br/>Trace Store<br/>TraceQL]
        end

        subgraph "Visualization"
            DASH[6 Dashboards<br/>Executive / RED / Infra<br/>Black Friday / Logs / Traces]
            EXPLORE[Explore<br/>Ad-hoc PromQL / LogQL / TraceQL]
        end

        subgraph "Grafana IRM"
            ALERT[Grafana Alerting<br/>5 Unified Rules]
            SLO[Grafana Cloud SLO<br/>Checkout 99.9%<br/>Burn-Rate Alerting]
            ONCALL[Grafana OnCall<br/>Escalation + Dedup]
        end

        subgraph "Notifications"
            SLACK[Slack]
            PD[PagerDuty]
        end
    end

    USER --> CDN
    CDN --> SF
    SF --> EP
    SYNTH -.->|probes| CDN
    SYNTH -.->|probes| SF

    EP --> SHOPIFY
    EP --> REDIS
    EP --> SQL
    EP --> LOGIC
    EP --> JOBS
    EP --> SEARCH
    EP --> NLP
    EP --> PAY

    SF -.->|metrics + logs + traces| ALLOY
    EP -.->|metrics + logs + traces| ALLOY
    JOBS -.->|metrics + logs + traces| ALLOY
    SEARCH -.->|metrics + logs + traces| ALLOY
    REDIS -.->|metrics| ALLOY
    SQL -.->|metrics + logs| ALLOY
    LOGIC -.->|logs| ALLOY

    ALLOY ==>|Prometheus remote_write| MIMIR
    ALLOY ==>|Loki push API| LOKI
    ALLOY ==>|OTLP gRPC :4317| TEMPO

    MIMIR --> DASH
    LOKI --> DASH
    TEMPO --> DASH
    MIMIR --> EXPLORE
    LOKI --> EXPLORE
    TEMPO --> EXPLORE

    MIMIR --> ALERT
    ALERT --> SLO
    ALERT --> ONCALL
    ONCALL --> SLACK
    ONCALL --> PD

    SYNTH -.->|results| MIMIR

    style ALLOY fill:#ff9900,stroke:#cc7a00,color:#fff
    style MIMIR fill:#7b42bc,stroke:#5a2d91,color:#fff
    style LOKI fill:#2d9cdb,stroke:#1a7ab5,color:#fff
    style TEMPO fill:#e74c3c,stroke:#c0392b,color:#fff
    style SLO fill:#27ae60,stroke:#1e8449,color:#fff
    style SYNTH fill:#f39c12,stroke:#d68910,color:#fff
```

---

## 3. Data Flow — Telemetry Pipeline

```mermaid
flowchart LR
    subgraph "Azure Services"
        A1[Store Frontend]
        A2[Platform App]
        A3[Jobs API]
        A4[Search API]
        A5[Redis]
        A6[SQL Database]
    end

    subgraph "Grafana Alloy"
        direction TB
        S1[Prometheus Scrape<br/>/metrics endpoints]
        S2[Log Collection<br/>stdout JSON + Azure Diag]
        S3[OTLP Receiver<br/>gRPC :4317 / HTTP :4318]
        L[Label Injection<br/>cluster / namespace / service / environment]
    end

    subgraph "Grafana Cloud"
        M[Mimir<br/>prometheus-prod-66]
        K[Loki<br/>logs-prod-042]
        T[Tempo<br/>tempo-prod-30]
    end

    subgraph "Consumers"
        D[Dashboards]
        AL[Alert Rules]
        SL[SLO Engine]
        E[Explore]
    end

    A1 & A2 & A3 & A4 -->|/metrics| S1
    A1 & A2 & A3 & A4 -->|JSON logs| S2
    A1 & A2 & A3 & A4 -->|OTLP traces| S3
    A5 -->|metrics| S1
    A6 -->|metrics + slow query logs| S1 & S2

    S1 & S2 & S3 --> L

    L -->|remote_write| M
    L -->|push| K
    L -->|OTLP export| T

    M --> D & AL & SL & E
    K --> D & E
    T --> D & E

    style M fill:#7b42bc,stroke:#5a2d91,color:#fff
    style K fill:#2d9cdb,stroke:#1a7ab5,color:#fff
    style T fill:#e74c3c,stroke:#c0392b,color:#fff
```

---

## 4. Cross-Signal Correlation Flow

```mermaid
flowchart LR
    subgraph "The Problem (Before)"
        I1[InfluxDB<br/>CPU spike on node] -.->|manual timestamp match| I2[Splunk<br/>Search for error logs] -.->|manual service name match| I3[New Relic<br/>Find related trace]
        I1 ~~~ I4[30-60 min MTTR penalty]
    end

    subgraph "The Solution (After)"
        G1[Mimir Metric<br/>Error rate spike] -->|exemplar click| G2[Tempo Trace<br/>Failing request path]
        G2 -->|logs icon| G3[Loki Logs<br/>Error details + stack trace]
        G3 -->|traceID link| G2
        G1 ~~~ G4[< 5 min to root cause]
    end

    style I4 fill:#e74c3c,stroke:#c0392b,color:#fff
    style G4 fill:#27ae60,stroke:#1e8449,color:#fff
```

---

## 5. Tool Replacement Summary

```mermaid
graph LR
    subgraph "Current (3 Tools, 3 Silos)"
        OLD1[InfluxDB + Telegraf<br/>Infra Metrics]
        OLD2[Splunk + Forwarder<br/>Logs]
        OLD3[New Relic + Agent<br/>APM / Traces]
    end

    subgraph "Proposed (1 Platform)"
        NEW1[Mimir<br/>All Metrics]
        NEW2[Loki<br/>All Logs]
        NEW3[Tempo<br/>All Traces]
        NEW4[Alloy<br/>Single Collector]
        NEW5[IRM<br/>Alerting + SLO + OnCall]
        NEW6[Synthetic Monitoring<br/>Proactive Checks]
    end

    OLD1 -->|replaced by| NEW1
    OLD2 -->|replaced by| NEW2
    OLD3 -->|replaced by| NEW3
    OLD1 & OLD2 & OLD3 -.->|3 agents replaced by| NEW4
    OLD1 & OLD2 & OLD3 -.->|3 alerting systems replaced by| NEW5

    style OLD1 fill:#e74c3c,stroke:#c0392b,color:#fff
    style OLD2 fill:#e74c3c,stroke:#c0392b,color:#fff
    style OLD3 fill:#e74c3c,stroke:#c0392b,color:#fff
    style NEW1 fill:#7b42bc,stroke:#5a2d91,color:#fff
    style NEW2 fill:#2d9cdb,stroke:#1a7ab5,color:#fff
    style NEW3 fill:#e67e22,stroke:#d35400,color:#fff
    style NEW4 fill:#ff9900,stroke:#cc7a00,color:#fff
    style NEW5 fill:#27ae60,stroke:#1e8449,color:#fff
    style NEW6 fill:#f39c12,stroke:#d68910,color:#fff
```

---

## 6. Grafana Cloud Instance Details

| Component | Endpoint | Region |
|---|---|---|
| Grafana UI | `https://goldenderrick40.grafana.net` | US East (prod-us-east-3) |
| Mimir (Metrics) | `prometheus-prod-66-prod-us-east-3.grafana.net` | US East (mimir-prod-66) |
| Loki (Logs) | `logs-prod-042.grafana.net` | US East (prod-us-east-3) |
| Tempo (Traces) | `tempo-prod-30-prod-us-east-3.grafana.net` | US East (tempo-prod-30) |
| Alertmanager | `alertmanager.grafana.net` | US East (prod-us-east-3) |

---

*These diagrams are designed for the OA Practical presentation. Render in any Mermaid-compatible viewer or paste into Grafana Cloud's text panel.*
