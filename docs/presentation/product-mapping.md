# Ensemble — Grafana Product-to-Pain-Point Mapping

> **Document Purpose**: Maps each Grafana Cloud product to specific Ensemble pain points identified during discovery. This document supports the demo narrative by connecting product capabilities directly to business problems. Reference during Part 2 of the demo script.

---

## Mapping Summary

| Grafana Product | Replaces | Primary Pain Point | Gap IDs Addressed |
|---|---|---|---|
| **Mimir** | InfluxDB | Fragmented metrics — infra and app metrics in separate tools | GAP-C1, GAP-C3, GAP-H3 |
| **Loki** | Splunk | Log ingestion lag at peak volume, no trace correlation | GAP-C1, GAP-M1, GAP-M3 |
| **Tempo** | New Relic | Vendor-locked traces with no log/metric correlation | GAP-C1, GAP-M1, GAP-M2 |
| **Alloy** | Telegraf + Splunk Forwarder + NR Agent | Three separate agents with inconsistent coverage across clouds | GAP-C3, GAP-H1 |
| **OnCall** | Kapacitor + Splunk Alerts + NR Alerts | Fragmented alerting — three systems, no unified escalation | GAP-H4 |
| **SLO** | Nothing (net new) | No error budget tracking, no burn-rate alerting | GAP-C2 |

---

## Detailed Product Mappings

### 1. Grafana Cloud Mimir — Unified Metrics

**Replaces**: InfluxDB + Telegraf

**Ensemble Pain Points Solved**:

| Pain Point | Current Impact | How Mimir Solves It |
|---|---|---|
| Infrastructure and application metrics live in separate tools | Engineers check InfluxDB for CPU/memory, then switch to New Relic for request rates — no single view of service health | Mimir stores both infrastructure metrics (via Alloy Prometheus scrape) and application RED metrics (via OTel SDK) in one backend. One query language (PromQL), one data source. |
| No unified RED metrics across all services | New Relic provides partial application metrics for instrumented services only; no consistent metric naming | Every service exposes Prometheus metrics on `/metrics`. Alloy scrapes all annotated pods. Consistent metric names (`http_requests_total`, `http_request_duration_seconds`) across the entire fleet. |
| No Kubernetes platform metrics | InfluxDB captures node-level resources but not HPA decisions, pod lifecycle events, or scheduling failures | Mimir receives K8s metrics via Alloy's Kubernetes integration — pod resource utilization, HPA scaling, node conditions — all queryable alongside application metrics. |
| Multi-cloud metrics inconsistency | InfluxDB agents may not be deployed identically on AKS primary and AWS secondary | Alloy deploys identically on both clusters with consistent `cluster` and `namespace` labels. Mimir dashboards filter by label — one dashboard, both clouds. |
| No SLI metrics for SLO tracking | No tool provides the success-ratio metrics needed for error budget calculation | Mimir stores the `http_requests_total` metrics (by status code and service) that power the checkout SLO definition in Grafana Cloud SLO. |

**Black Friday relevance**: During the outage, InfluxDB showed CPU climbing but could not answer "which service is causing it" or "what is the request error rate." Mimir provides both answers from a single query.

---

### 2. Grafana Cloud Loki — Scalable Log Aggregation

**Replaces**: Splunk

**Ensemble Pain Points Solved**:

| Pain Point | Current Impact | How Loki Solves It |
|---|---|---|
| Log ingestion lag during peak traffic | Splunk throttled or dropped logs during Black Friday-scale volume (10x normal). Critical error logs from payment/checkout were delayed precisely when they were most needed. | Loki is designed for horizontal scalability. Ingestion scales with volume — no throttling, no dropped logs during traffic surges. |
| No log-to-trace correlation | Splunk logs and New Relic traces are completely isolated. Engineers manually match timestamps and service names across two UIs, adding 5–15 minutes per investigation. | Loki log lines include `traceID` fields. Clicking a trace ID opens the corresponding trace in Tempo. One click from log to trace — zero manual correlation. |
| Three separate query languages | Engineers must know SPL (Splunk), InfluxQL/Flux (InfluxDB), and NRQL (New Relic). Skill fragmentation means not every engineer can effectively query every tool during an incident. | LogQL for logs, PromQL for metrics, TraceQL for traces — all within the same Grafana UI. Consistent patterns, one platform to learn. |
| Expensive at scale | Splunk licensing is cost-sensitive to ingestion volume. Peak events drive disproportionate cost spikes. | Loki's label-based indexing is significantly more cost-efficient for high-volume log ingestion. Alloy pipeline stages enable filtering and sampling before ingestion. |
| Logs are a diagnostic dead end | Splunk logs cannot link to the metric anomaly that triggered the investigation or the trace that shows the request flow. Logs exist in isolation. | Loki is natively integrated with Mimir (metrics) and Tempo (traces) in Grafana. From a log line, pivot to the trace. From a dashboard metric, drill into the logs. Full round-trip correlation. |

**Black Friday relevance**: Splunk ingestion lag during the outage meant critical payment error logs arrived late or were lost. Loki eliminates this bottleneck and adds the trace correlation that would have cut investigation time from 30+ minutes to under 5.

---

### 3. Grafana Cloud Tempo — Vendor-Neutral Distributed Tracing

**Replaces**: New Relic APM

**Ensemble Pain Points Solved**:

| Pain Point | Current Impact | How Tempo Solves It |
|---|---|---|
| Vendor lock-in on trace format | New Relic uses proprietary instrumentation. Migration or integration with other tools is costly. Per-host pricing scales poorly with Kubernetes (ephemeral pods, auto-scaling). | Tempo is OpenTelemetry-native. OTel SDK instrumentation is vendor-neutral — traces can be sent to any OTel-compatible backend. No lock-in. |
| Traces are siloed from logs and metrics | New Relic traces cannot link to Splunk logs or InfluxDB metrics. The diagnostic value of distributed tracing is severely limited when you cannot see the corresponding logs or metric context. | Tempo traces link to Loki logs (via trace ID) and Mimir metrics (via exemplars). Full cross-signal correlation in one UI. |
| Incomplete service instrumentation | New Relic agents may not be deployed on all services. CDN, database, and edge layer are likely uninstrumented. | OTel SDK is embedded in every service. Alloy's OTLP receiver collects traces from all annotated pods. Service map shows the complete dependency graph. |
| External dependency blind spot | Traces terminate at Ensemble's service boundary. No visibility into payment gateway latency or error rates from Ensemble's perspective. | OTel instrumentation captures outbound HTTP spans to the payment gateway — latency, status codes, error rates. Tempo service maps show external dependencies as nodes with health indicators. |
| No trace-to-metric correlation | Cannot pivot from a slow trace to the metric dashboard showing the broader pattern. Each investigation starts from scratch. | Mimir metrics include exemplars that link directly to Tempo trace IDs. Click an exemplar on a latency graph → see the exact trace. |

**Black Friday relevance**: During the cascading failure, New Relic showed payment timeouts but could not correlate them with the database connection pool saturation visible in InfluxDB. Tempo + Mimir exemplars would have shown the connection in one click.

---

### 4. Grafana Alloy — Unified Telemetry Collector

**Replaces**: Telegraf (InfluxDB agent) + Splunk Universal Forwarder + New Relic Agent

**Ensemble Pain Points Solved**:

| Pain Point | Current Impact | How Alloy Solves It |
|---|---|---|
| Three separate collection agents | Each tool requires its own agent: Telegraf for metrics, Splunk Forwarder for logs, New Relic Agent for traces. Three agents to deploy, configure, upgrade, and troubleshoot on every node. | Alloy is a single binary that collects metrics (Prometheus scrape), logs (Kubernetes log collection), and traces (OTLP receiver). One agent, one config, one deployment. |
| Inconsistent multi-cloud coverage | Agent deployment may differ between AKS primary and AWS secondary. Coverage drift is likely — AWS secondary probably has less monitoring than AKS primary. | Alloy deploys as a DaemonSet with identical configuration on both clusters. Same config file, same labels, same coverage. Zero drift. |
| No auto-discovery of new services | Adding a new service requires manual configuration in each of the three agents. Services can be deployed without monitoring if the agent config is not updated. | Alloy uses Kubernetes service discovery. Any pod with the `grafana.com/scrape: "true"` annotation is automatically discovered and scraped. New services get monitoring within seconds of deployment. |
| No consistent labeling across signals | Metrics from InfluxDB, logs from Splunk, and traces from New Relic use different label/tag schemas. Correlating signals requires manual mapping of service names, cluster identifiers, and namespaces. | Alloy injects consistent labels (`cluster`, `namespace`, `service`, `environment`) on all telemetry — metrics, logs, and traces. Same label, same value, across all signals. |
| Kubernetes event blindness | No agent collects Kubernetes platform events (pod evictions, OOMKills, HPA scaling, scheduling failures). These events are invisible to the monitoring stack. | Alloy's `loki.source.kubernetes_events` component collects K8s events and forwards them to Loki. Events are visible on dashboards alongside metrics and application logs. |

**Black Friday relevance**: During the outage, three agents collected three types of data into three backends with three different label schemas. Correlating "CPU is high on node X" (InfluxDB) with "checkout errors on pod Y" (Splunk) with "payment timeout trace Z" (New Relic) required manual effort. Alloy eliminates this by ensuring all signals share the same labels from the point of collection.

---

### 5. Grafana OnCall — Unified Alerting and Escalation

**Replaces**: Kapacitor (InfluxDB alerting) + Splunk Alerts + New Relic Alerts

**Ensemble Pain Points Solved**:

| Pain Point | Current Impact | How OnCall Solves It |
|---|---|---|
| Three separate alerting systems | Kapacitor fires infrastructure alerts, Splunk fires log-based alerts, New Relic fires APM alerts. No unified view of "what is currently broken." | Grafana Alerting provides a single alert rule engine across all data sources (Mimir, Loki, Tempo). One alert list, one severity scale, one UI. |
| No alert deduplication | The same underlying issue (e.g., payment service degradation) may trigger alerts in all three tools simultaneously. Engineers receive redundant, potentially contradictory notifications. | OnCall deduplicates alerts by grouping related signals. One incident, one notification thread, one escalation path. |
| No unified escalation path | Each tool routes alerts to different channels with different severity definitions. There is no single on-call rotation that spans all three monitoring platforms. | OnCall provides a unified escalation policy: Slack for all alerts, PagerDuty for critical severity. Every alert reaches at least two notification channels. |
| No dashboard deep-links in alerts | When an alert fires, engineers must manually navigate to the relevant dashboard in the relevant tool. Under pressure, this wastes critical minutes. | Every Grafana alert rule includes a `dashboard_url` annotation that deep-links to the relevant investigation dashboard. One click from alert to context. |
| Alert fatigue from noise | Overlapping alerting systems fire duplicate or low-value alerts, eroding trust in the monitoring stack. Engineers start ignoring alerts. | Unified alert rules with consistent severity levels and deduplication reduce noise. SLO burn-rate alerts replace noisy threshold-based alerts with meaningful, customer-impact-based signals. |

**Black Friday relevance**: During the outage, multiple tools fired alerts independently. Engineers received notifications from different channels with different severity scales. The lack of a unified escalation path likely delayed focused response by 5–15 minutes.

---

### 6. Grafana Cloud SLO — Error Budget and Burn-Rate Alerting

**Replaces**: Nothing — this is a net new capability

**Ensemble Pain Points Solved**:

| Pain Point | Current Impact | How SLO Solves It |
|---|---|---|
| No SLO/SLI framework | Ensemble has no formal reliability targets. There is no objective measure of "how reliable is the checkout service this month?" Alerting is threshold-based (CPU > 80%) rather than customer-impact-based. | Grafana Cloud SLO defines the checkout service at 99.9% availability (0.1% error budget ≈ 43 min/month). The team can now answer "are we meeting our reliability target?" with data. |
| No early warning for gradual degradation | Threshold-based alerts fire when a metric crosses a static line. They miss gradual degradation — a slow increase in error rate that hasn't yet crossed the threshold but is burning error budget at an unsustainable rate. | Multi-window burn-rate alerting detects both fast burns (5m window — rapid degradation) and slow burns (1h window — gradual degradation). The Black Friday outage likely had a slow burn phase that went undetected. |
| No data-driven reliability decisions | Without error budgets, the team cannot make informed tradeoffs between shipping features and investing in reliability. Every reliability discussion is subjective. | Error budget remaining provides an objective metric: "We have 20 minutes of budget left this month. We should not ship risky changes until the budget resets." |
| Reactive incident detection | All current alerting is reactive — it detects problems after they cross a threshold. There is no predictive signal that says "at this burn rate, we will breach our target in 4 hours." | Burn-rate alerting is predictive. A fast-burn alert on the 5m window fires when the current error rate, if sustained, would exhaust the monthly error budget within hours. This provides actionable lead time. |
| No compliance or reporting baseline | There is no historical record of service reliability over time. Post-incident reviews cannot reference "we were at 99.95% before the incident and dropped to 98.2% during." | The 30-day compliance window tracks historical SLO attainment. Monthly reports show reliability trends, error budget consumption patterns, and the impact of specific incidents on the overall target. |

**Black Friday relevance**: The outage had early warning signals — gradual error rate increase, slow latency climb — that threshold-based alerts missed. A burn-rate alert on the checkout SLO would have fired 15–30 minutes before the cascading failure became customer-visible, giving the team time to respond proactively.

---

## Cross-Cutting Capabilities

Beyond individual product mappings, the Grafana Cloud platform provides capabilities that address pain points spanning multiple products:

| Capability | Pain Point | Products Involved |
|---|---|---|
| **Cross-signal correlation** (metric → log → trace in one click) | 3 UIs, 3 query languages, 30–60 min MTTR penalty during incidents | Mimir + Loki + Tempo + Grafana Explore |
| **Consistent labeling** across all signals | Different label schemas across InfluxDB, Splunk, New Relic prevent automated correlation | Alloy (label injection at collection) |
| **Configuration as code** | No reproducible monitoring setup; manual dashboard/alert creation | Terraform Grafana provider + all products |
| **Single pane of glass** | Three separate dashboarding UIs (Chronograf, Splunk Dashboards, New Relic Dashboards) | Grafana dashboards across all data sources |
| **Multi-cloud unified view** | AKS and AWS monitored inconsistently with no side-by-side comparison | Alloy (consistent collection) + Mimir/Loki/Tempo (label-based filtering) |

---

*Document generated as part of the Ensemble Observability Architect engagement preparation. Validates: Requirements 8.3.*
