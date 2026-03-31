# Ensemble — Current Architecture & Observability Assessment

> **Document Purpose**: Pre-discovery baseline for the Observability Architect engagement. Captures what is known about Ensemble's infrastructure, current monitoring posture, and identified observability gaps. This document informs the discovery conversation and grounds the proposed Grafana Cloud solution.

---

## 1. Company Context

Ensemble is a large, mid-range clothing retailer with a significant online presence. The e-commerce platform is the primary revenue channel, handling product browsing, cart management, checkout, and payment processing. Ensemble recently suffered a **high-profile Black Friday outage** that resulted in extended downtime during peak traffic, significant revenue loss, and reputational damage. The incident exposed critical weaknesses in the company's monitoring and incident response capabilities.

---

## 1b. Confirmed Azure Architecture (from Discovery)

The following architecture details were confirmed during the discovery phase:

| Component | Azure Service | Role |
|---|---|---|
| CDN | Azure Cloud CDN | Static asset delivery, TLS termination, geographic routing |
| Frontend | Store Frontend (Azure hosted) | Customer-facing web application |
| Core Backend | Ensemble Platform App | Central business logic, orchestrates all backend services |
| Product Sync | Shopify Bulk API | Product catalog synchronization with Shopify |
| Cache | Azure Cache for Redis | Session management, cart state, hot-path caching |
| Database | Azure SQL Database | Orders, users, inventory, persistent storage |
| Workflows | Azure Logic Apps | Workflow automation (order processing, notifications) |
| Background Jobs | Cloud Jobs API | Async background processing |
| Search | Search API | Product search and discovery |
| NLP | Cloud Natural Language API | Content processing and categorization |
| Payments | 3rd Party Payment Gateway | External payment processing |

This confirms a monolithic-ish platform app pattern (Ensemble Platform App as the central hub) rather than a pure microservices architecture. The Platform App orchestrates calls to specialized Azure services and external APIs.

---

## 2. Infrastructure Tiers

### 2.1 CDN / Edge Layer

| Attribute | Detail |
|---|---|
| **Role** | Static asset delivery (images, CSS, JS bundles), TLS termination, DDoS mitigation, geographic request routing |
| **Likely Components** | CDN provider (e.g., Akamai, Cloudflare, or Azure Front Door), edge caching rules, WAF policies |
| **Traffic Pattern** | Absorbs the majority of read traffic for static content; proxies dynamic requests to the web tier |
| **Scaling Model** | Managed by CDN provider; scales transparently with request volume |

### 2.2 Web Tier

| Attribute | Detail |
|---|---|
| **Role** | Serves the customer-facing storefront, renders product pages, manages user sessions, proxies API calls to backend services |
| **Likely Components** | Web frontend application (containerized), load balancer (Azure LB or AWS ALB), ingress controller on Kubernetes |
| **Hosting** | AKS (primary), AWS (secondary) — multi-cloud topology |
| **Port** | 8080 |
| **Scaling Model** | Horizontal Pod Autoscaler (HPA) based on CPU/request rate; critical during traffic surges |

### 2.3 Application Tier

The application tier is a set of backend microservices handling core business logic:

| Service | Port | Responsibility | Key Dependencies |
|---|---|---|---|
| **API Gateway** | 8081 | Request routing, authentication, rate limiting | Product Catalog, Cart/Checkout |
| **Product Catalog** | 8082 | Product search, inventory reads, category browsing | Database |
| **Cart / Checkout** | 8083 | Cart state management, order placement, checkout orchestration | Payment Service, Database |
| **Payment Service** | 8084 | Payment processing, refund handling, external payment gateway integration | External payment provider (simulated) |

All services are containerized and deployed on Kubernetes (AKS primary cluster). The API Gateway acts as the single entry point for all client-to-backend communication.

### 2.4 Data Tier

| Attribute | Detail |
|---|---|
| **Role** | Persistent storage for product catalog, inventory, orders, user accounts, cart state |
| **Likely Components** | PostgreSQL (port 5432) as the primary relational database; possible Redis layer for session/cart caching |
| **Hosting** | Managed database service (Azure Database for PostgreSQL or Amazon RDS) or self-managed on Kubernetes |
| **Scaling Model** | Vertical scaling with read replicas; connection pooling via PgBouncer or similar |
| **Backup** | Assumed automated daily snapshots with point-in-time recovery |

---

## 3. Multi-Cloud Topology

Ensemble operates a **multi-cloud topology** with AKS as the primary platform and AWS as a secondary environment.

```
┌─────────────────────────────────────┐
│         AKS Primary Cluster         │
│  namespace: aks-primary             │
│                                     │
│  ┌──────────┐  ┌──────────────────┐ │
│  │ Frontend  │  │  API Gateway     │ │
│  └──────────┘  └──────────────────┘ │
│  ┌──────────┐  ┌──────────────────┐ │
│  │ Product   │  │  Cart/Checkout   │ │
│  │ Catalog   │  │                  │ │
│  └──────────┘  └──────────────────┘ │
│  ┌──────────┐  ┌──────────────────┐ │
│  │ Payment   │  │  Database        │ │
│  └──────────┘  └──────────────────┘ │
└─────────────────────────────────────┘

┌─────────────────────────────────────┐
│       AWS Secondary Cluster         │
│  namespace: aws-secondary           │
│                                     │
│  ┌──────────┐  ┌──────────────────┐ │
│  │ Frontend  │  │  API Gateway     │ │
│  │ (replica) │  │  (replica)       │ │
│  └──────────┘  └──────────────────┘ │
└─────────────────────────────────────┘
```

- **AKS Primary**: Runs the full service stack (all 6 tiers). Handles the majority of production traffic.
- **AWS Secondary**: Runs replicas of edge-facing services (frontend, API gateway) for geographic distribution or failover. Namespace-separated with `aws-secondary` labels.
- **Cross-cloud concerns**: Service discovery, configuration drift, and inconsistent monitoring coverage across clouds are known risk areas.

---

## 4. Architecture Diagram

```mermaid
graph TB
    subgraph "CDN / Edge Layer"
        CDN[CDN Provider<br/>Static Assets & WAF]
    end

    subgraph "Web Tier"
        LB[Load Balancer / Ingress]
        FE_AKS[Web Frontend<br/>AKS Primary :8080]
        FE_AWS[Web Frontend<br/>AWS Secondary :8080]
    end

    subgraph "Application Tier"
        AG[API Gateway :8081]
        PC[Product Catalog :8082]
        CC[Cart / Checkout :8083]
        PS[Payment Service :8084]
    end

    subgraph "Data Tier"
        DB[(PostgreSQL :5432)]
        CACHE[(Redis Cache)]
    end

    subgraph "External"
        PAY_GW[External Payment Gateway]
    end

    subgraph "Current Monitoring Stack"
        INFLUX[InfluxDB<br/>Infrastructure Metrics]
        SPLUNK[Splunk<br/>Log Aggregation]
        NR[New Relic<br/>APM & Traces]
    end

    CDN --> LB
    LB --> FE_AKS
    LB --> FE_AWS
    FE_AKS --> AG
    FE_AWS --> AG
    AG --> PC
    AG --> CC
    PC --> DB
    CC --> PS
    CC --> DB
    PS --> PAY_GW

    FE_AKS -.->|session cache| CACHE
    CC -.->|cart cache| CACHE

    FE_AKS -.->|metrics| INFLUX
    AG -.->|metrics| INFLUX
    DB -.->|metrics| INFLUX

    FE_AKS -.->|logs| SPLUNK
    AG -.->|logs| SPLUNK
    PC -.->|logs| SPLUNK
    CC -.->|logs| SPLUNK
    PS -.->|logs| SPLUNK

    AG -.->|APM traces| NR
    PC -.->|APM traces| NR
    CC -.->|APM traces| NR
    PS -.->|APM traces| NR
```

---

## 5. Current Monitoring Tool Inventory

### 5.1 InfluxDB — Infrastructure Metrics

| Attribute | Detail |
|---|---|
| **Role** | Time-series database for infrastructure-level metrics: CPU, memory, disk I/O, network throughput, container resource utilization |
| **MELT Coverage** | **Metrics** (infrastructure only) |
| **Likely Agents** | Telegraf agents on nodes or a Prometheus-compatible scraper writing to InfluxDB |
| **Strengths** | High write throughput for time-series data; good for infrastructure dashboards; mature retention policies |
| **Coverage Gaps** | No application-level metrics (request rates, error rates, latency percentiles). No log or trace correlation. No built-in alerting workflow — requires Kapacitor or external tooling. Limited service-level visibility. |

### 5.2 Splunk — Log Aggregation

| Attribute | Detail |
|---|---|
| **Role** | Centralized log collection, indexing, and search across all services and infrastructure components |
| **MELT Coverage** | **Logs** |
| **Likely Agents** | Splunk Universal Forwarder or HTTP Event Collector (HEC) on each node/pod |
| **Strengths** | Powerful search (SPL), mature log management, compliance-friendly retention, broad ecosystem |
| **Coverage Gaps** | Expensive at scale — log volume during Black Friday likely caused ingestion lag or dropped events. No native trace correlation (logs are isolated from request flows). Limited real-time alerting compared to purpose-built systems. No metrics collection. Separate UI from infrastructure metrics (InfluxDB) creates context-switching during incidents. |

### 5.3 New Relic — Application Performance Monitoring

| Attribute | Detail |
|---|---|
| **Role** | APM instrumentation for backend services: transaction tracing, error tracking, service maps, slow query detection |
| **MELT Coverage** | **Traces** (partial), **Metrics** (application-level, partial) |
| **Likely Agents** | New Relic language agents embedded in each service runtime |
| **Strengths** | Rich APM features, automatic service maps, error analytics, deployment markers |
| **Coverage Gaps** | Likely not instrumented on all services (CDN, database, edge layer may be blind). Traces are siloed — no correlation with Splunk logs or InfluxDB metrics. Vendor lock-in on trace format. Cost scales with host count and data ingest. No infrastructure metrics (relies on InfluxDB for that). Limited Kubernetes-native visibility (pod lifecycle, HPA events). |

### 5.4 Tool Coverage Summary

| Observability Domain | InfluxDB | Splunk | New Relic | Gap? |
|---|:---:|:---:|:---:|:---:|
| Infrastructure metrics (CPU, memory, disk) | ✅ | ❌ | ❌ | — |
| Application metrics (RED: rate, errors, duration) | ❌ | ❌ | ⚠️ Partial | **Yes** |
| Kubernetes metrics (pod lifecycle, HPA, restarts) | ⚠️ Partial | ❌ | ❌ | **Yes** |
| Centralized logging | ❌ | ✅ | ❌ | — |
| Structured log correlation with traces | ❌ | ❌ | ❌ | **Yes** |
| Distributed tracing | ❌ | ❌ | ✅ | — |
| Cross-signal correlation (metrics ↔ logs ↔ traces) | ❌ | ❌ | ❌ | **Critical** |
| Real-time alerting with escalation | ❌ | ⚠️ Basic | ⚠️ Basic | **Yes** |
| SLO/SLI tracking | ❌ | ❌ | ❌ | **Critical** |
| CDN / Edge observability | ❌ | ❌ | ❌ | **Yes** |
| Multi-cloud unified view | ❌ | ❌ | ❌ | **Critical** |

---

## 6. Observability Blind Spots

The following blind spots are derived from the fragmented tooling landscape and the known Black Friday outage. Each represents a gap where Ensemble lacks the visibility needed to detect, diagnose, or resolve incidents effectively.

### Blind Spot 1: No Cross-Signal Correlation

| Attribute | Detail |
|---|---|
| **Description** | InfluxDB, Splunk, and New Relic operate as isolated silos. There is no mechanism to pivot from a metric anomaly (InfluxDB) to the related logs (Splunk) to the causal trace (New Relic) within a single workflow. Engineers must manually context-switch between three separate UIs, mentally correlating timestamps and service names. |
| **Impact** | **Critical**. During the Black Friday outage, MTTR was likely extended by 30–60+ minutes because responders had to manually cross-reference data across tools. Under pressure, this leads to misdiagnosis and wasted effort chasing symptoms rather than root causes. |
| **Related Tools** | InfluxDB, Splunk, New Relic (all three) |

### Blind Spot 2: No SLO/SLI Framework

| Attribute | Detail |
|---|---|
| **Description** | Ensemble has no formal Service Level Objectives or Indicators. There is no error budget tracking, no burn-rate alerting, and no objective measure of service reliability over time. Alerting is threshold-based (e.g., CPU > 80%) rather than customer-impact-based. |
| **Impact** | **Critical**. Without SLOs, the team cannot distinguish between "the system is slow" and "we are burning error budget at a rate that will breach our reliability target in 4 hours." This makes it impossible to prioritize incidents or make data-driven decisions about reliability investments. The Black Friday outage likely had early warning signals that went unnoticed because there was no burn-rate alert. |
| **Related Tools** | None (no tool currently provides this) |

### Blind Spot 3: CDN and Edge Layer Visibility Gap

| Attribute | Detail |
|---|---|
| **Description** | The CDN/edge layer has no monitoring integration with the internal observability stack. CDN cache hit rates, origin pull latency, edge error rates, and geographic performance distribution are either unavailable or locked in the CDN provider's own dashboard. |
| **Impact** | **High**. During Black Friday, CDN cache invalidation or origin overload could cascade into backend saturation without any early warning in the monitoring stack. The team would only see the downstream effect (backend errors) without understanding the upstream cause (CDN misconfiguration or cache miss storm). |
| **Related Tools** | None (CDN metrics not integrated) |

### Blind Spot 4: Multi-Cloud Observability Fragmentation

| Attribute | Detail |
|---|---|
| **Description** | The AKS primary and AWS secondary environments likely have inconsistent monitoring coverage. InfluxDB agents may not be deployed identically across both clouds. New Relic instrumentation may differ. There is no unified view showing the health of both clusters side-by-side with consistent labels and dashboards. |
| **Impact** | **High**. If traffic fails over to AWS secondary during an AKS incident, the team may have degraded or no visibility into the secondary environment. This creates a dangerous situation where failover appears successful but is actually degraded, and the team cannot see it. |
| **Related Tools** | InfluxDB (partial), New Relic (partial) |

### Blind Spot 5: Kubernetes-Native Event Blindness

| Attribute | Detail |
|---|---|
| **Description** | Kubernetes platform events — pod evictions, OOMKills, CrashLoopBackOff, HPA scaling decisions, node pressure conditions, failed scheduling — are not systematically collected or correlated with application metrics. InfluxDB captures node-level resource metrics but not Kubernetes control plane events. |
| **Impact** | **High**. During Black Friday traffic surges, HPA scaling events, pod scheduling failures, and resource pressure conditions are critical signals. Without them, the team sees "service is slow" but cannot determine whether the cause is insufficient replicas, node resource exhaustion, or application-level issues. |
| **Related Tools** | InfluxDB (partial node metrics only) |

### Blind Spot 6: Payment Service End-to-End Trace Gap

| Attribute | Detail |
|---|---|
| **Description** | The payment service integrates with an external payment gateway. Traces from New Relic likely terminate at the boundary of Ensemble's infrastructure. There is no visibility into the latency, error rate, or availability of the external payment provider from Ensemble's perspective. Synthetic monitoring of the payment path is absent. |
| **Impact** | **Medium**. Payment failures during Black Friday could originate from the external provider, but without end-to-end trace visibility, the team would waste time investigating internal services before concluding the issue is external. This delays escalation to the payment provider. |
| **Related Tools** | New Relic (traces stop at service boundary) |

### Blind Spot 7: Log Volume Saturation During Peak Events

| Attribute | Detail |
|---|---|
| **Description** | Splunk ingestion has finite capacity and is cost-sensitive to volume. During Black Friday-scale traffic (10x normal), log volume spikes proportionally. Splunk may throttle, drop, or delay log ingestion precisely when logs are most needed for incident diagnosis. There is no adaptive sampling or priority-based log routing. |
| **Impact** | **Medium**. The irony of log-based monitoring: logs become least reliable exactly when they are most needed. During the Black Friday outage, critical error logs from the payment or checkout service may have been delayed or lost in the ingestion backlog, further extending MTTR. |
| **Related Tools** | Splunk |

---

## 7. Assumptions

> **Important**: The following statements are assumptions based on common patterns for a retailer of Ensemble's size and the limited facts provided. These must be validated during the discovery conversation.

| # | Assumption | Confidence | Basis |
|---|---|---|---|
| A1 | The e-commerce platform uses a microservices architecture deployed on Kubernetes | **High** | AKS is confirmed as primary platform; microservices are standard for large e-commerce |
| A2 | PostgreSQL is the primary relational database | **Medium** | Common choice for e-commerce; port 5432 referenced in service design |
| A3 | Redis or a similar in-memory store is used for session and cart caching | **Medium** | Standard pattern for e-commerce platforms requiring low-latency reads |
| A4 | The CDN provider is a major vendor (Akamai, Cloudflare, or Azure Front Door) | **Medium** | Large retailers typically use enterprise CDN; Azure Front Door is likely given AKS primary |
| A5 | Telegraf is the collection agent for InfluxDB | **Medium** | Telegraf is the standard agent in the InfluxDB ecosystem |
| A6 | Splunk Universal Forwarder or HEC is used for log shipping | **Medium** | Standard Splunk deployment pattern for containerized environments |
| A7 | New Relic language agents are embedded in backend services but not in the database or CDN | **High** | APM agents are typically deployed in application runtimes, not infrastructure components |
| A8 | There is no centralized incident management platform (e.g., PagerDuty, Opsgenie) integrated across all three tools | **Medium** | Tool fragmentation suggests alerting is also fragmented |
| A9 | HPA is configured for at least the frontend and API gateway services | **Medium** | Standard Kubernetes scaling pattern for traffic-facing services |
| A10 | The Black Friday outage involved cascading failures across multiple services, not a single point of failure | **High** | High-profile outages at scale are almost always cascading; fragmented monitoring makes cascades harder to detect early |
| A11 | The AWS secondary environment has less monitoring coverage than AKS primary | **Medium** | Secondary/DR environments are commonly under-instrumented |
| A12 | There is no unified on-call rotation or escalation policy that spans all three monitoring tools | **Medium** | Three separate tools typically means three separate alerting configurations |

---

## 8. Known Facts

These are confirmed details from the engagement brief — not assumptions.

| # | Fact | Source |
|---|---|---|
| F1 | Ensemble is a large, mid-range clothing retailer with significant online presence | Engagement brief |
| F2 | Ensemble recently suffered a high-profile Black Friday outage | Engagement brief |
| F3 | Current monitoring tools: InfluxDB (infrastructure metrics), Splunk (log aggregation), New Relic (APM) | Engagement brief |
| F4 | Primary infrastructure runs on AKS (Azure Kubernetes Service) | Engagement brief |
| F5 | Secondary infrastructure runs on AWS | Engagement brief |
| F6 | The architecture follows a multi-cloud topology | Engagement brief |
| F7 | The platform includes: web frontend, API gateway, product catalog, cart/checkout, payment service, database | Engagement brief |
| F8 | CDN/edge layer exists for static asset delivery | Engagement brief |

---

## 9. Key Questions for Discovery

Based on the blind spots and assumptions above, the following high-priority questions should be addressed early in the discovery conversation:

1. **What was the root cause of the Black Friday outage?** Was it a single service failure, cascading failure, or infrastructure capacity issue?
2. **How long was MTTR?** What was the timeline from first alert to resolution, and which tool surfaced the first signal?
3. **Is there any correlation capability today?** Can engineers pivot from a metric to a log to a trace without leaving a single tool?
4. **What is the current alerting and on-call structure?** Are alerts from all three tools routed to the same team, or are they siloed?
5. **What is the monitoring coverage on the AWS secondary environment?** Is it at parity with AKS primary?
6. **Are there any SLOs or SLIs defined today?** Even informal ones (e.g., "checkout should respond in under 2 seconds")?
7. **What is the annual spend across InfluxDB, Splunk, and New Relic?** What is the total cost of ownership including operational overhead of maintaining three separate platforms?

---

*Document generated as part of the Ensemble Observability Architect engagement preparation. All assumptions are clearly marked and should be validated during the discovery phase.*
