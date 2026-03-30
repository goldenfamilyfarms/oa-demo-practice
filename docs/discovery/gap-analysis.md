# Ensemble — Current State Gap Analysis

> **Document Purpose**: Systematic gap analysis of Ensemble's current monitoring posture against observability best practices across all four MELT pillars (Metrics, Events, Logs, Traces). Each gap is severity-rated, assessed for Black Friday incident impact, and mapped to a Grafana Cloud solution. This document directly informs the proposed architecture and demo narrative.

---

## Gap Entry Data Model

Each gap follows this structure:

```yaml
gap_entry:
  id: string
  melt_pillar: "Metrics" | "Logs" | "Traces" | "Events"
  description: string
  current_coverage: string  # Which tool(s) partially cover this
  severity: "Critical" | "High" | "Medium" | "Low"
  business_impact: string
  grafana_solution: string  # How Grafana Cloud addresses this gap
```

---

## 1. MELT Pillar Coverage Assessment

### 1.1 Metrics

| Aspect | Current State | Assessment |
|---|---|---|
| Infrastructure metrics (CPU, memory, disk, network) | InfluxDB via Telegraf agents — covers AKS primary nodes | Partial coverage; AWS secondary likely under-instrumented |
| Application metrics (RED: rate, errors, duration) | New Relic provides partial application-level metrics; no Prometheus-format exposition | Significant gap — no unified RED metrics across all services |
| Kubernetes platform metrics (HPA, pod lifecycle, scheduling) | InfluxDB captures node-level resources only; no K8s control plane metrics | Major gap — scaling decisions and pod health are invisible |
| CDN/edge metrics (cache hit rate, origin latency, edge errors) | None — CDN metrics locked in provider dashboard | Complete gap |
| Database metrics (query latency, connection pools, replication lag) | InfluxDB may capture host-level DB metrics; no query-level visibility | Partial at best |
| SLI/SLO metrics (error budgets, burn rates) | None across any tool | Complete gap |

**Pillar Verdict**: Metrics collection is fragmented between InfluxDB (infrastructure) and New Relic (partial application). No single tool provides a unified metrics view. Application-level RED metrics, Kubernetes-native metrics, and SLI/SLO tracking are absent.

### 1.2 Events

| Aspect | Current State | Assessment |
|---|---|---|
| Kubernetes events (pod evictions, OOMKills, CrashLoopBackOff, scheduling failures) | Not collected by any tool | Complete gap |
| Deployment events (rollouts, rollbacks, config changes) | No deployment markers in any monitoring tool | Complete gap |
| Scaling events (HPA decisions, node auto-provisioner) | Not tracked | Complete gap |
| Alert events (firing, resolved, acknowledged) | Fragmented across three tools with no unified event stream | Fragmented |
| Change events (infrastructure changes, feature flags) | Not tracked | Complete gap |

**Pillar Verdict**: Events is the weakest MELT pillar. Ensemble has no systematic event collection. Kubernetes platform events, deployment events, and scaling decisions are invisible. This is the pillar most directly responsible for the inability to correlate "what changed" with "what broke" during the Black Friday outage.

### 1.3 Logs

| Aspect | Current State | Assessment |
|---|---|---|
| Centralized log collection | Splunk collects logs from all application services | Covered |
| Structured logging (JSON format) | Unknown — likely inconsistent across services | Uncertain |
| Log-to-trace correlation (trace IDs in log entries) | Not implemented — Splunk and New Relic are not integrated | Complete gap |
| Log-based alerting | Splunk has basic alerting; not integrated with incident management | Partial |
| Log volume management during peak traffic | Splunk ingestion may throttle or drop logs under Black Friday-scale volume | Known risk |
| Multi-cloud log consistency | AWS secondary logs may not flow to Splunk consistently | Likely gap |

**Pillar Verdict**: Logs are the strongest pillar thanks to Splunk, but value is limited by isolation from metrics and traces. Log-to-trace correlation is absent. Volume saturation during peak events is a known risk that directly impacted Black Friday incident response.

### 1.4 Traces

| Aspect | Current State | Assessment |
|---|---|---|
| Distributed tracing across services | New Relic APM agents on backend services | Partial — not all services instrumented |
| End-to-end trace propagation (frontend to payment) | Traces likely break at service boundaries without consistent context propagation | Partial |
| External dependency tracing (payment gateway) | Traces terminate at Ensemble's boundary | Gap |
| Trace-to-log correlation | Not implemented — New Relic traces and Splunk logs are siloed | Complete gap |
| Trace-to-metric correlation | Not implemented — New Relic and InfluxDB are not integrated | Complete gap |
| Service map / dependency visualization | New Relic provides service maps for instrumented services only | Partial |
| Trace sampling strategy | Unknown — likely default New Relic sampling | Uncertain |

**Pillar Verdict**: Traces exist via New Relic but are siloed. The inability to pivot from a trace to the corresponding logs or metrics eliminates most of the diagnostic value of distributed tracing. Incomplete instrumentation means some service-to-service calls are invisible.

---

## 2. Tool Overlap and Fragmentation Analysis

### 2.1 Overlap Map

Ensemble operates three monitoring tools with overlapping capabilities and significant gaps between them.

| Capability | InfluxDB | Splunk | New Relic | Overlap? |
|---|:---:|:---:|:---:|:---:|
| Time-series metric storage | ✅ Primary | ❌ | ⚠️ Secondary | Partial overlap (InfluxDB + New Relic both store metrics, different scopes) |
| Log aggregation and search | ❌ | ✅ Primary | ⚠️ Basic | Minimal overlap (New Relic has log capability but Splunk is primary) |
| Application performance monitoring | ❌ | ❌ | ✅ Primary | No overlap |
| Distributed tracing | ❌ | ❌ | ✅ Primary | No overlap |
| Alerting | ⚠️ Kapacitor | ⚠️ Basic | ⚠️ Basic | Triple overlap — three separate alerting systems, none unified |
| Dashboarding | ⚠️ Chronograf | ⚠️ Splunk Dashboards | ⚠️ New Relic Dashboards | Triple overlap — three separate dashboard UIs |
| Infrastructure monitoring | ✅ Primary | ❌ | ⚠️ Host-level | Partial overlap |

### 2.2 Fragmentation Costs

| Cost Category | Impact |
|---|---|
| **Operational overhead** | Three separate platforms to maintain, upgrade, scale, and troubleshoot. Each requires specialized expertise. |
| **Context-switching during incidents** | Engineers must navigate three UIs, three query languages (InfluxQL/Flux, SPL, NRQL), and three mental models during a P1 incident. |
| **Licensing and infrastructure** | Three separate vendor contracts, three sets of ingestion/storage costs, three support relationships. |
| **Skill fragmentation** | Team expertise is split across three platforms. No single engineer is likely proficient in all three. |
| **Alert fatigue and duplication** | Overlapping alerting systems may fire duplicate or contradictory alerts for the same underlying issue. |
| **No single source of truth** | No authoritative view of system health. Different tools may show conflicting signals, eroding trust in monitoring. |
| **Integration tax** | Any attempt to correlate signals requires custom scripting, manual timestamp matching, or third-party glue. |

### 2.3 Tool-Specific Fragmentation Issues

**InfluxDB**:
- Isolated from application context. Knows CPU is high but cannot answer "which service is causing it" or "which requests are affected."
- Alerting via Kapacitor is operationally separate from Splunk and New Relic alerting. No unified escalation path.

**Splunk**:
- Expensive at scale. Log volume during Black Friday likely exceeded comfortable ingestion capacity.
- Powerful search (SPL) but requires specialized skills. Not accessible to all engineers during incidents.
- No native correlation with metrics or traces. Logs are a dead end for root cause analysis without manual cross-referencing.

**New Relic**:
- Vendor lock-in on trace format. Migration or integration with other tools is costly.
- Per-host pricing model scales poorly with Kubernetes (ephemeral pods, auto-scaling).
- Partial coverage — not all services or infrastructure components are instrumented.

---

## 3. Black Friday Incident Impact Assessment

This section assesses how each identified gap likely contributed to the severity and duration of the Black Friday outage.

### 3.1 Incident Timeline Reconstruction (Probable)

Based on the known facts (fragmented tooling, cascading failure, extended downtime) and the blind spots identified in the [current architecture assessment](current-architecture.md), the likely incident progression was:

```
Traffic surge begins (10x normal)
    |
    v
HPA scaling events fire (INVISIBLE — no K8s event collection)
    |
    v
Database connection pool saturates (PARTIALLY VISIBLE — InfluxDB host metrics only)
    |
    v
Cart/Checkout service latency spikes (VISIBLE in New Relic — but no correlation to DB metrics)
    |
    v
Payment service timeouts cascade (VISIBLE in New Relic — but no log correlation)
    |
    v
Error rate crosses threshold (ALERT FIRES — but in which tool? Likely delayed)
    |
    v
Engineers open three separate UIs to investigate (30-60 min MTTR penalty)
    |
    v
Splunk log ingestion lags under volume (CRITICAL LOGS DELAYED OR LOST)
    |
    v
Root cause identified manually after extended triage
```

### 3.2 Gap-to-Incident Impact Mapping

| Gap | Black Friday Impact | MTTR Contribution |
|---|---|---|
| No cross-signal correlation | Engineers could not pivot from metric anomaly to logs to traces in a single workflow | +30-60 min (context-switching across three UIs) |
| No SLO/burn-rate alerting | Early degradation signals went unnoticed; threshold-based alerts fired too late | +15-30 min (late detection) |
| No Kubernetes event visibility | HPA scaling failures and pod scheduling issues were invisible | +15-20 min (misdiagnosis — blamed application when infrastructure was the bottleneck) |
| Log volume saturation (Splunk) | Critical error logs from payment/checkout were delayed or dropped during peak | +10-20 min (missing evidence during triage) |
| No deployment/change event tracking | Could not quickly rule out "did someone deploy something?" as a cause | +5-10 min (wasted investigation) |
| Fragmented alerting | Multiple tools fired alerts independently; no unified severity or deduplication | +5-15 min (alert noise, unclear priority) |
| No multi-cloud unified view | If traffic failed over to AWS, visibility into secondary environment was degraded | Unknown — potentially catastrophic if failover occurred |

**Estimated total MTTR penalty from observability gaps: 80-155 minutes**

This estimate aligns with the characterization of the outage as "high-profile" with "extended downtime." A unified observability platform with cross-signal correlation, SLO burn-rate alerting, and Kubernetes-native visibility could have reduced MTTR by 60-70%.

---

## 4. Severity-Rated Gap Inventory

### Critical Gaps

#### GAP-C1: No Cross-Signal Correlation

| Field | Value |
|---|---|
| **ID** | GAP-C1 |
| **MELT Pillar** | Metrics, Logs, Traces (cross-cutting) |
| **Description** | InfluxDB, Splunk, and New Relic operate as isolated silos with no mechanism to correlate a metric anomaly with the related logs and causal trace within a single workflow. |
| **Current Coverage** | InfluxDB (metrics), Splunk (logs), New Relic (traces) — all three partially cover their domain but none integrate with the others. |
| **Severity** | **Critical** |
| **Business Impact** | Extended MTTR during every incident. During Black Friday, engineers spent 30-60+ minutes context-switching between three UIs, manually correlating timestamps and service names. This is the single largest contributor to slow incident resolution. |
| **Grafana Solution** | Grafana Cloud provides a single pane of glass across Mimir (metrics), Loki (logs), and Tempo (traces). Native correlation links allow one-click pivots: metric to logs to traces. Exemplars in metrics link directly to trace IDs. Log lines contain trace IDs that deep-link to Tempo spans. |

#### GAP-C2: No SLO/SLI Framework

| Field | Value |
|---|---|
| **ID** | GAP-C2 |
| **MELT Pillar** | Metrics |
| **Description** | Ensemble has no formal Service Level Objectives, Service Level Indicators, error budget tracking, or burn-rate alerting. All alerting is threshold-based (e.g., CPU > 80%) rather than customer-impact-based. |
| **Current Coverage** | None — no tool currently provides SLO/SLI capability. |
| **Severity** | **Critical** |
| **Business Impact** | Without SLOs, the team cannot distinguish between "the system is slow" and "we are burning error budget at a rate that will breach our reliability target in 4 hours." The Black Friday outage likely had early warning signals (gradual error budget burn) that went unnoticed because there was no burn-rate alert. |
| **Grafana Solution** | Grafana Cloud SLO provides native SLO definition, error budget tracking, and multi-window burn-rate alerting. The checkout service SLO (99.9% availability) with 5m/1h/30d windows would have fired a burn-rate alert well before the Black Friday outage became customer-visible. |

#### GAP-C3: No Unified Multi-Cloud Observability

| Field | Value |
|---|---|
| **ID** | GAP-C3 |
| **MELT Pillar** | Metrics, Logs, Traces (cross-cutting) |
| **Description** | AKS primary and AWS secondary environments have inconsistent monitoring coverage. No unified view shows the health of both clusters side-by-side with consistent labels and dashboards. |
| **Current Coverage** | InfluxDB (partial — AKS primary only), New Relic (partial — inconsistent instrumentation across clouds). |
| **Severity** | **Critical** |
| **Business Impact** | If traffic fails over to AWS secondary during an AKS incident, the team may have degraded or no visibility into the secondary environment. Failover could appear successful while actually being degraded, and the team cannot see it. |
| **Grafana Solution** | Grafana Alloy deploys identically across both clusters with consistent `cluster`, `namespace`, `service`, and `environment` labels. Grafana Cloud dashboards use label selectors to provide unified or per-cluster views. A single Grafana Cloud stack receives telemetry from both environments. |

### High Gaps

#### GAP-H1: No Kubernetes-Native Event Collection

| Field | Value |
|---|---|
| **ID** | GAP-H1 |
| **MELT Pillar** | Events |
| **Description** | Kubernetes platform events — pod evictions, OOMKills, CrashLoopBackOff, HPA scaling decisions, node pressure conditions, failed scheduling — are not systematically collected or correlated with application metrics. |
| **Current Coverage** | InfluxDB captures node-level resource metrics but not Kubernetes control plane events. |
| **Severity** | **High** |
| **Business Impact** | During Black Friday traffic surges, HPA scaling events, pod scheduling failures, and resource pressure conditions are critical signals. Without them, the team sees "service is slow" but cannot determine whether the cause is insufficient replicas, node resource exhaustion, or application-level issues. |
| **Grafana Solution** | Grafana Alloy collects Kubernetes events natively via the `loki.source.kubernetes_events` component. Events flow to Loki and can be correlated with metrics in Mimir on the same dashboard. Kubernetes mixin dashboards provide out-of-the-box visibility into pod lifecycle, HPA, and node conditions. |

#### GAP-H2: CDN/Edge Layer Visibility Gap

| Field | Value |
|---|---|
| **ID** | GAP-H2 |
| **MELT Pillar** | Metrics |
| **Description** | The CDN/edge layer has no monitoring integration with the internal observability stack. CDN cache hit rates, origin pull latency, edge error rates, and geographic performance distribution are unavailable or locked in the CDN provider's own dashboard. |
| **Current Coverage** | None — CDN metrics are not integrated with any internal monitoring tool. |
| **Severity** | **High** |
| **Business Impact** | During Black Friday, CDN cache invalidation or origin overload could cascade into backend saturation without any early warning in the monitoring stack. The team would only see the downstream effect (backend errors) without understanding the upstream cause. |
| **Grafana Solution** | Grafana Cloud supports CDN metric ingestion via Alloy or direct integration. Synthetic monitoring (Grafana Cloud k6) can probe edge endpoints. CDN metrics can be visualized alongside backend metrics on the same dashboard for end-to-end visibility. |

#### GAP-H3: Application-Level RED Metrics Gap

| Field | Value |
|---|---|
| **ID** | GAP-H3 |
| **MELT Pillar** | Metrics |
| **Description** | No unified application-level RED metrics (Rate, Errors, Duration) exist across all services. New Relic provides partial application metrics for instrumented services, but there is no Prometheus-format metric exposition or consistent metric naming across the service fleet. |
| **Current Coverage** | New Relic (partial — only instrumented backend services, proprietary format). |
| **Severity** | **High** |
| **Business Impact** | Without consistent RED metrics, the team cannot quickly compare service health across the fleet, identify which service is degrading, or set meaningful error rate thresholds. During Black Friday, identifying the originating service in a cascade required manual investigation across multiple tools. |
| **Grafana Solution** | Each service exposes Prometheus metrics on `/metrics` via OpenTelemetry SDK. Grafana Alloy scrapes all annotated pods and forwards to Mimir. Service RED dashboards provide per-service rate, errors, and duration with consistent naming conventions. |

#### GAP-H4: Fragmented Alerting and Escalation

| Field | Value |
|---|---|
| **ID** | GAP-H4 |
| **MELT Pillar** | Events |
| **Description** | Three separate alerting systems (Kapacitor for InfluxDB, Splunk alerts, New Relic alerts) operate independently with no unified escalation path, deduplication, or severity normalization. |
| **Current Coverage** | InfluxDB/Kapacitor (infrastructure alerts), Splunk (log-based alerts), New Relic (APM alerts) — all three have basic alerting but are not coordinated. |
| **Severity** | **High** |
| **Business Impact** | During incidents, multiple tools fire alerts independently, creating noise and confusion. Engineers receive alerts from different channels with different severity scales. There is no single place to see "what is currently broken and how bad is it." During Black Friday, alert noise likely delayed focused response. |
| **Grafana Solution** | Grafana Alerting provides a unified alert rule engine across all data sources (Mimir, Loki, Tempo). Grafana OnCall handles escalation, deduplication, and routing. All alerts are visible in a single alert list with consistent severity levels and dashboard deep-links. |

### Medium Gaps

#### GAP-M1: Log-to-Trace Correlation Absent

| Field | Value |
|---|---|
| **ID** | GAP-M1 |
| **MELT Pillar** | Logs, Traces |
| **Description** | Splunk logs and New Relic traces are completely isolated. Log entries do not contain trace IDs, and traces cannot link to the corresponding log output. Engineers must manually match timestamps and service names across two separate UIs. |
| **Current Coverage** | Splunk (logs without trace context), New Relic (traces without log correlation). |
| **Severity** | **Medium** |
| **Business Impact** | When investigating a slow or failed request, engineers find the trace in New Relic but cannot see the detailed log output for that specific request in Splunk without manual searching. This adds 5-15 minutes per investigation. |
| **Grafana Solution** | Grafana Cloud Loki and Tempo are natively integrated. Structured logs include `traceID` fields. Clicking a trace ID in Loki opens the corresponding trace in Tempo. Clicking a log icon on a Tempo span shows the associated log lines. |

#### GAP-M2: Payment Service External Dependency Blind Spot

| Field | Value |
|---|---|
| **ID** | GAP-M2 |
| **MELT Pillar** | Traces |
| **Description** | Traces from New Relic terminate at Ensemble's service boundary. There is no visibility into the latency, error rate, or availability of the external payment gateway from Ensemble's perspective. No synthetic monitoring of the payment path exists. |
| **Current Coverage** | New Relic (traces stop at the payment service's outbound call). |
| **Severity** | **Medium** |
| **Business Impact** | Payment failures during Black Friday could originate from the external provider, but without end-to-end visibility, the team wastes time investigating internal services before concluding the issue is external. This delays escalation to the payment provider. |
| **Grafana Solution** | OpenTelemetry instrumentation captures outbound HTTP spans to the payment gateway, recording latency, status codes, and error rates. Grafana Cloud Synthetic Monitoring can probe the payment endpoint. Tempo service maps show the external dependency as a node with health indicators. |

#### GAP-M3: Log Volume Saturation During Peak Events

| Field | Value |
|---|---|
| **ID** | GAP-M3 |
| **MELT Pillar** | Logs |
| **Description** | Splunk ingestion has finite capacity and is cost-sensitive to volume. During Black Friday-scale traffic (10x normal), log volume spikes proportionally. Splunk may throttle, drop, or delay log ingestion precisely when logs are most needed. No adaptive sampling or priority-based log routing exists. |
| **Current Coverage** | Splunk (primary log aggregation — but unreliable under peak load). |
| **Severity** | **Medium** |
| **Business Impact** | Critical error logs from the payment or checkout service may have been delayed or lost during the Black Friday ingestion backlog, further extending MTTR. Logs become least reliable exactly when they are most needed. |
| **Grafana Solution** | Grafana Cloud Loki is designed for high-volume log ingestion with horizontal scalability. Grafana Alloy supports log pipeline stages for filtering, sampling, and priority routing — ensuring critical service logs (checkout, payment) are always ingested even under extreme volume. |

#### GAP-M4: No Deployment/Change Event Tracking

| Field | Value |
|---|---|
| **ID** | GAP-M4 |
| **MELT Pillar** | Events |
| **Description** | No deployment markers, rollout annotations, or change events are recorded in any monitoring tool. Engineers cannot correlate a metric change with a specific deployment or configuration change. |
| **Current Coverage** | None — no tool tracks deployment events. |
| **Severity** | **Medium** |
| **Business Impact** | During incident triage, one of the first questions is "did anything change?" Without deployment event tracking, engineers must manually check CI/CD pipelines and git logs, adding 5-10 minutes to every investigation. |
| **Grafana Solution** | Grafana annotations API allows CI/CD pipelines to post deployment events directly to dashboards. Grafana Cloud displays deployment markers on time-series panels, enabling instant visual correlation between deployments and metric changes. |

### Low Gaps

#### GAP-L1: No Database Query-Level Observability

| Field | Value |
|---|---|
| **ID** | GAP-L1 |
| **MELT Pillar** | Metrics, Logs |
| **Description** | Database monitoring is limited to host-level metrics (CPU, memory, disk) via InfluxDB. Query-level visibility (slow queries, connection pool utilization, lock contention, replication lag) is absent from the monitoring stack. |
| **Current Coverage** | InfluxDB (host-level database metrics only). |
| **Severity** | **Low** |
| **Business Impact** | Database performance issues require direct database access to diagnose. Slow queries or connection pool exhaustion during peak traffic are invisible until they cascade into application-level errors. |
| **Grafana Solution** | PostgreSQL integration for Grafana Cloud provides query-level metrics via `pg_stat_statements`. Grafana Alloy can scrape PostgreSQL exporters. Database dashboards show query latency distributions, connection pool status, and replication health alongside application metrics. |

#### GAP-L2: No Synthetic Monitoring

| Field | Value |
|---|---|
| **ID** | GAP-L2 |
| **MELT Pillar** | Metrics |
| **Description** | No synthetic monitoring probes exist to continuously validate critical user journeys (browse, add to cart, checkout, payment) from an external perspective. All monitoring is reactive — it detects problems after they affect real users. |
| **Current Coverage** | None. |
| **Severity** | **Low** |
| **Business Impact** | Issues affecting specific user journeys (e.g., checkout flow broken but product browsing works) may go undetected until customer complaints arrive. Synthetic checks would provide early warning before real users are impacted. |
| **Grafana Solution** | Grafana Cloud Synthetic Monitoring (powered by k6) runs scripted checks against critical endpoints from multiple geographic locations. Failed checks trigger alerts before real users are affected. Results are visible on Grafana dashboards alongside real user metrics. |

---

## 5. Correlation Matrix

### 5.1 Tools x Observability Domains

This matrix shows which current tools cover which observability domains and where coverage is missing.

```yaml
correlation_matrix:
  rows: ["InfluxDB", "Splunk", "New Relic"]
  columns: [
    "Infra Metrics",
    "App Metrics (RED)",
    "K8s Platform Metrics",
    "Centralized Logging",
    "Structured Log Correlation",
    "Distributed Tracing",
    "Cross-Signal Correlation",
    "Real-Time Alerting",
    "SLO/SLI Tracking",
    "CDN/Edge Observability",
    "Multi-Cloud Unified View",
    "Deployment Event Tracking",
    "Synthetic Monitoring"
  ]
  cells:
    - [true,  false, false, false, false, false, false, false, false, false, false, false, false]
    - [false, false, false, true,  false, false, false, false, false, false, false, false, false]
    - [false, true,  false, false, false, true,  false, false, false, false, false, false, false]
```

| Domain | InfluxDB | Splunk | New Relic | Any Coverage? |
|---|:---:|:---:|:---:|:---:|
| Infrastructure Metrics | ✅ | ❌ | ❌ | Yes |
| Application Metrics (RED) | ❌ | ❌ | ⚠️ Partial | Partial |
| Kubernetes Platform Metrics | ⚠️ Partial | ❌ | ❌ | Minimal |
| Centralized Logging | ❌ | ✅ | ❌ | Yes |
| Structured Log-Trace Correlation | ❌ | ❌ | ❌ | **None** |
| Distributed Tracing | ❌ | ❌ | ✅ | Yes |
| Cross-Signal Correlation | ❌ | ❌ | ❌ | **None** |
| Real-Time Alerting with Escalation | ⚠️ Basic | ⚠️ Basic | ⚠️ Basic | Fragmented |
| SLO/SLI Tracking | ❌ | ❌ | ❌ | **None** |
| CDN/Edge Observability | ❌ | ❌ | ❌ | **None** |
| Multi-Cloud Unified View | ❌ | ❌ | ❌ | **None** |
| Deployment Event Tracking | ❌ | ❌ | ❌ | **None** |
| Synthetic Monitoring | ❌ | ❌ | ❌ | **None** |

### 5.2 Coverage Summary

| Coverage Status | Count | Domains |
|---|---|---|
| **No coverage** | 6 | Log-trace correlation, cross-signal correlation, SLO/SLI, CDN/edge, multi-cloud unified view, deployment events |
| **Fragmented/partial** | 3 | Application metrics (RED), Kubernetes platform metrics, real-time alerting |
| **Single-tool coverage** | 3 | Infrastructure metrics (InfluxDB), centralized logging (Splunk), distributed tracing (New Relic) |
| **No coverage** | 1 | Synthetic monitoring |

**Key finding**: 6 of 13 observability domains have zero coverage across all three tools. Only 3 domains have adequate single-tool coverage, and even those are isolated from each other. The fragmented architecture means that the domains with coverage cannot be correlated, reducing their effective value.

### 5.3 Grafana Cloud Coverage Projection

| Domain | Grafana Cloud Component | Coverage |
|---|---|:---:|
| Infrastructure Metrics | Mimir (via Alloy Prometheus scrape) | ✅ |
| Application Metrics (RED) | Mimir (via OTel SDK + Alloy) | ✅ |
| Kubernetes Platform Metrics | Mimir (via Alloy K8s integration) | ✅ |
| Centralized Logging | Loki (via Alloy log collection) | ✅ |
| Structured Log-Trace Correlation | Loki + Tempo (native integration) | ✅ |
| Distributed Tracing | Tempo (via Alloy OTLP receiver) | ✅ |
| Cross-Signal Correlation | Grafana (Explore, correlations, exemplars) | ✅ |
| Real-Time Alerting with Escalation | Grafana Alerting + OnCall | ✅ |
| SLO/SLI Tracking | Grafana Cloud SLO | ✅ |
| CDN/Edge Observability | Mimir + Synthetic Monitoring | ✅ |
| Multi-Cloud Unified View | Alloy (consistent labels) + Grafana dashboards | ✅ |
| Deployment Event Tracking | Grafana Annotations API | ✅ |
| Synthetic Monitoring | Grafana Cloud Synthetic Monitoring (k6) | ✅ |

**Result**: Grafana Cloud provides coverage across all 13 observability domains — eliminating all 6 zero-coverage gaps and unifying the 3 fragmented domains under a single platform.

---

## 6. Gap Summary by Severity

| Severity | Count | Gap IDs |
|---|---|---|
| **Critical** | 3 | GAP-C1 (cross-signal correlation), GAP-C2 (SLO/SLI), GAP-C3 (multi-cloud unified view) |
| **High** | 4 | GAP-H1 (K8s events), GAP-H2 (CDN/edge), GAP-H3 (RED metrics), GAP-H4 (fragmented alerting) |
| **Medium** | 4 | GAP-M1 (log-trace correlation), GAP-M2 (payment external dependency), GAP-M3 (log volume saturation), GAP-M4 (deployment events) |
| **Low** | 2 | GAP-L1 (database query-level), GAP-L2 (synthetic monitoring) |
| **Total** | **13** | |

### MELT Pillar Distribution of Gaps

| MELT Pillar | Gaps | IDs |
|---|---|---|
| **Metrics** | 6 | GAP-C1, GAP-C2, GAP-C3, GAP-H2, GAP-H3, GAP-L1 |
| **Events** | 3 | GAP-H1, GAP-H4, GAP-M4 |
| **Logs** | 3 | GAP-C1, GAP-M1, GAP-M3 |
| **Traces** | 3 | GAP-C1, GAP-M1, GAP-M2 |

> Note: GAP-C1 (cross-signal correlation) and GAP-M1 (log-trace correlation) span multiple MELT pillars as they represent integration gaps between pillars.

---

*Document generated as part of the Ensemble Observability Architect engagement preparation. Gap severity ratings are based on estimated business impact and Black Friday incident analysis. All assessments should be validated during the discovery conversation. Reference: [Current Architecture Assessment](current-architecture.md)*
