# Ensemble Observability Demo — Presentation Script

> **Format**: 90-minute Observability Architect interview
> **Audience**: Grafana hiring panel
> **Structure**: Current state problems → Proposed architecture → Live demo walkthrough → ROI summary

---

## Part 1: Current State Problems (15 minutes)

### Opening (2 minutes)

> "Thank you for the opportunity. I've spent time investigating Ensemble's infrastructure and monitoring posture. What I found is a pattern I've seen at many large retailers — capable tools deployed in isolation, creating dangerous blind spots that compound under pressure. Let me walk you through what I found and how Grafana Cloud solves it."

### The Fragmented Monitoring Stack (5 minutes)

**Key talking points:**

- Ensemble runs three separate monitoring tools with no integration between them:
  - **InfluxDB** — infrastructure metrics (CPU, memory, disk) via Telegraf agents
  - **Splunk** — centralized log aggregation and search
  - **New Relic** — APM traces for backend services
- Each tool covers its domain adequately in isolation, but there is **zero cross-signal correlation**
- Engineers must context-switch between three UIs, three query languages (InfluxQL/Flux, SPL, NRQL), and three mental models during every incident
- 6 of 13 observability domains have **zero coverage** across all three tools:
  - Log-trace correlation
  - Cross-signal correlation
  - SLO/SLI tracking
  - CDN/edge observability
  - Multi-cloud unified view
  - Deployment event tracking

### The Black Friday Outage (5 minutes)

**Key talking points:**

- Ensemble suffered a high-profile Black Friday outage — extended downtime during peak traffic, significant revenue loss, reputational damage
- Probable failure cascade:
  1. Traffic surge (10x normal) → HPA scaling events fire (**invisible** — no K8s event collection)
  2. Database connection pool saturates (**partially visible** — InfluxDB host metrics only)
  3. Cart/Checkout latency spikes (**visible** in New Relic — but no correlation to DB metrics)
  4. Payment service timeouts cascade (**visible** in New Relic — but no log correlation)
  5. Engineers open three separate UIs to investigate → **30–60 min MTTR penalty**
  6. Splunk log ingestion lags under volume → **critical logs delayed or lost**
- Estimated MTTR penalty from observability gaps: **80–155 minutes**
- Root cause: not a single service failure — it was a **cascading failure made invisible by fragmented monitoring**

### Three Critical Gaps (3 minutes)

| Gap | Severity | Black Friday Impact |
|---|---|---|
| **No cross-signal correlation** — cannot pivot from metric → log → trace in one workflow | Critical | +30–60 min MTTR (context-switching across 3 UIs) |
| **No SLO/burn-rate alerting** — threshold-based alerts fired too late | Critical | +15–30 min (late detection, no early warning) |
| **No unified multi-cloud view** — AKS and AWS monitored inconsistently | Critical | Unknown — potentially catastrophic if failover occurred blind |

> "The Black Friday outage wasn't caused by a lack of tools. It was caused by a lack of integration. Ensemble has three good tools that can't talk to each other. That's what we're going to fix."

---

## Part 2: Proposed Architecture (10 minutes)

### Grafana Cloud Solution Overview (5 minutes)

> "The proposed architecture replaces three siloed tools with a single unified observability platform. Every signal — metrics, logs, traces — flows through one collector, into one backend, and is queryable from one UI with native cross-signal correlation."

**Architecture walkthrough** (reference `docs/presentation/proposed-architecture.md` for the Mermaid diagram):

- **Grafana Alloy** replaces Telegraf, Splunk Forwarder, and New Relic agents as a single collector
  - Deploys identically on AKS primary and AWS secondary
  - Auto-discovers pods via `grafana.com/scrape: "true"` annotation
  - Injects consistent labels: `cluster`, `namespace`, `service`, `environment`
- **Grafana Cloud Mimir** replaces InfluxDB for metrics
  - Receives Prometheus-format metrics via remote_write
  - Stores infrastructure AND application RED metrics in one place
- **Grafana Cloud Loki** replaces Splunk for logs
  - Horizontally scalable — no ingestion lag during traffic surges
  - Native trace ID correlation — click a log line, see the trace
- **Grafana Cloud Tempo** replaces New Relic for traces
  - OpenTelemetry-native — no vendor lock-in
  - Service maps, span waterfall, error trace analysis
- **Grafana Alerting + OnCall** replaces Kapacitor + Splunk alerts + New Relic alerts
  - Unified alert rules across all data sources
  - Single escalation path with Slack + PagerDuty routing
- **Grafana Cloud SLO** — net new capability (no current equivalent)
  - Checkout service 99.9% availability target
  - Multi-window burn-rate alerting (5m fast burn, 1h slow burn)
  - Error budget tracking: 0.1% ≈ 43 minutes/month

### Product-to-Pain-Point Mapping (3 minutes)

| Grafana Product | Replaces | Ensemble Pain Point Solved |
|---|---|---|
| **Mimir** | InfluxDB | Unified metrics — infra + application RED in one store |
| **Loki** | Splunk | Scalable logs with trace correlation, no peak-volume saturation |
| **Tempo** | New Relic | Open-standard traces with log + metric correlation |
| **Alloy** | Telegraf + Splunk Forwarder + NR Agent | Single collector, consistent labels, auto-discovery |
| **OnCall** | Fragmented alerting (3 tools) | Unified escalation, deduplication, Slack + PagerDuty |
| **SLO** | Nothing (gap) | Error budget tracking, burn-rate alerting — early warning |

### Configuration as Code (2 minutes)

> "Everything you're about to see is provisioned from code. Dashboards, alerts, SLOs, notification channels — all defined in Terraform and version-controlled. The entire environment rebuilds from `make all` in under 30 minutes."

- Terraform Grafana provider provisions: stack, dashboards, alert rules, SLOs, notification policies
- Dashboard JSON files exported and stored in `grafana/dashboards/`
- Alloy pipeline config in `grafana/alloy/config.alloy`
- Infrastructure in `infra/terraform/` (AKS + AWS modules)
- Services deployed via Helm chart (`infra/helm/ensemble-services/`)

---

## Part 3: Live Demo Walkthrough (50 minutes)

### 3.1 Executive Overview Dashboard (8 minutes)

**What it shows**: Platform-wide health at a glance — total RPS, error rate %, p50/p95/p99 latency, service health grid.

**Navigation steps**:
1. Open Grafana Cloud → navigate to your stack URL (e.g., `https://<stack-slug>.grafana.net`)
2. Click **Dashboards** in the left sidebar (grid icon)
3. Click the **Ensemble Demo** folder
4. Click **Executive Overview** dashboard
5. Alternatively, deep-link directly: `https://<stack-slug>.grafana.net/d/executive-overview/executive-overview`

**Demo talking points**:
- "This is the single pane of glass that didn't exist before. One dashboard shows the health of every service across both clusters."
- Point out the **Total Request Rate** panel — aggregate RPS across all services
- Point out the **Error Rate %** panel — "This is the number that matters. During Black Friday, this would have been the first signal."
- Walk through **p50, p95, p99 latency** panels — "p99 is where you catch the tail latency that affects your most important customers"
- Show the **Service Health Grid** — "Green/yellow/red at a glance. No more opening three tools to answer 'is anything broken?'"

**Transition**: "Let's drill into a specific service."

### 3.2 Service RED Metrics Dashboard (8 minutes)

**What it shows**: Per-service Rate, Errors, Duration for all 6 services with a template variable for service selection.

**Navigation steps**:
1. From the Executive Overview, click the service name in the health grid (if linked), OR:
2. Click **Dashboards** in the left sidebar
3. Click the **Ensemble Demo** folder
4. Click **Service RED Metrics** dashboard
5. Deep-link: `https://<stack-slug>.grafana.net/d/service-red-metrics/service-red-metrics`
6. Use the **service** dropdown at the top of the dashboard to select a specific service (e.g., `cart-checkout`, `payment`)

**Demo talking points**:
- Select **payment** service from the dropdown — "This is the service that cascaded during Black Friday"
- Show **Rate** panel — "Request rate per second. During the peak scenario, you'll see this climb."
- Show **Errors** panel — "Error count and error rate. The alert rule fires when this exceeds 1% over 5 minutes."
- Show **Duration** panel — "Latency distribution. The p99 alert fires when this exceeds 2x baseline (1 second)."
- Switch to **cart-checkout** — "Notice how the checkout service depends on payment. When payment degrades, checkout follows."

**Transition**: "Now let's look at the infrastructure underneath."

### 3.3 Infrastructure Dashboard (8 minutes)

**What it shows**: Kubernetes node health, pod resource utilization, HPA scaling, cluster capacity.

**Navigation steps**:
1. Click **Dashboards** in the left sidebar
2. Click the **Ensemble Demo** folder
3. Click **Infrastructure** dashboard
4. Deep-link: `https://<stack-slug>.grafana.net/d/infrastructure/infrastructure`

**Demo talking points**:
- Show **Node CPU Utilization** panel — "The CPU saturation alert fires at 80%. During Black Friday, this would have been climbing before the application-level symptoms appeared."
- Show **Node Memory Utilization** panel — "Same threshold. Memory pressure leads to OOMKills, which leads to pod restarts, which leads to cascading failures."
- Show **Pod Restarts** panel — "This is the Kubernetes-native visibility that was completely missing. CrashLoopBackOff, OOMKills — all visible here."
- Show **HPA Scaling** panel — "During Black Friday, HPA was scaling pods but nobody could see it. Now you can see scaling decisions in real time and correlate them with application metrics."
- Point out **cluster** label filtering — "Same dashboard works for both AKS primary and AWS secondary. One view, consistent labels."

**Transition**: "Let's simulate what Black Friday actually looked like."

### 3.4 Black Friday Simulation Dashboard (8 minutes)

**What it shows**: Traffic surge patterns, auto-scaling behavior, error spike correlation, degradation indicators.

**Navigation steps**:
1. Click **Dashboards** in the left sidebar
2. Click the **Ensemble Demo** folder
3. Click **Black Friday Simulation** dashboard
4. Deep-link: `https://<stack-slug>.grafana.net/d/black-friday-sim/black-friday-sim`

**Demo talking points**:
- "This dashboard is purpose-built for peak event monitoring. Let me show you what the Black Friday scenario looks like."
- If running the load test: `k6 run load-tests/peak.js` (ramps to ~500 RPS)
- Show **Traffic Ramp** panel — "Watch the request rate climb from baseline to 10x. This is the surge."
- Show **Error Spike Correlation** panel — "As traffic increases, errors start appearing. With Mimir + Loki on the same dashboard, you can see the metric spike AND the corresponding error logs side by side."
- Show **Degradation Indicators** panel — "Latency percentiles climbing, error budget burning. This is the early warning that was missing."
- Show **Auto-Scale Events** panel — "HPA scaling decisions visible in real time. You can see pods scaling up and correlate with the traffic ramp."

**Transition**: "When something goes wrong, the first thing you need is logs."

### 3.5 Log Exploration Dashboard (8 minutes)

**What it shows**: Pre-configured Loki queries for error logs, slow requests, payment failures.

**Navigation steps**:
1. Click **Dashboards** in the left sidebar
2. Click the **Ensemble Demo** folder
3. Click **Log Exploration** dashboard
4. Deep-link: `https://<stack-slug>.grafana.net/d/log-exploration/log-exploration`
5. For ad-hoc log queries, use **Explore** in the left sidebar → select **grafanacloud-logs** data source

**Demo talking points**:
- Show the **Error Logs** panel — "Pre-filtered to `level=error`. During an incident, this is your starting point."
- Show the **Payment Failures** panel — "Filtered to `service=payment` with error status. During Black Friday, these logs were delayed in Splunk. In Loki, they arrive in real time."
- Show the **Slow Requests** panel — "Requests exceeding latency thresholds. Each log line includes a trace ID."
- **Key demo moment — log-to-trace correlation**:
  1. Click on an error log line in the panel
  2. Look for the `traceID` field in the log details
  3. Click the **Tempo** link next to the trace ID
  4. This opens the trace in Tempo — "One click from log to trace. This is the correlation that was impossible with Splunk + New Relic."

**Transition**: "And that trace takes us to the full distributed view."

### 3.6 Distributed Tracing Dashboard (8 minutes)

**What it shows**: Service map, trace search, span waterfall, error trace examples.

**Navigation steps**:
1. Click **Dashboards** in the left sidebar
2. Click the **Ensemble Demo** folder
3. Click **Distributed Tracing** dashboard
4. Deep-link: `https://<stack-slug>.grafana.net/d/distributed-tracing/distributed-tracing`
5. For ad-hoc trace queries, use **Explore** in the left sidebar → select **grafanacloud-traces** data source

**Demo talking points**:
- Show the **Service Map** panel — "This is the dependency graph. Frontend → API Gateway → Product Catalog / Cart-Checkout → Payment → Database. Every arrow is a traced call."
- Show the **Trace Search** panel — "Search by service, status, duration. Find the slowest checkout requests or all failed payment calls."
- Show the **Span Waterfall** — click into a specific trace:
  1. Select a trace from the search results
  2. The waterfall shows every span: frontend → api-gateway → cart-checkout → payment → database
  3. "You can see exactly where time is spent. If payment is slow, you see it immediately."
- Show an **Error Trace** — filter for error traces:
  1. Filter traces by `status=error`
  2. Open an error trace
  3. "The error span is highlighted. You can see the error message, the service that failed, and every upstream service that was affected."
- **Key demo moment — trace-to-log correlation**:
  1. In the span detail view, click the **Logs** icon
  2. This shows the Loki log lines associated with this trace
  3. "Full round-trip: metric anomaly → dashboard → log → trace → back to logs. One platform, zero context-switching."

### 3.7 Alerting and SLO Demonstration (10 minutes)

#### Alert Rules

**Navigation steps**:
1. Click **Alerting** in the left sidebar (bell icon)
2. Click **Alert rules**
3. Expand the **Ensemble Alerts** folder
4. You will see two rule groups: **service-health** and **infrastructure**

**Demo talking points**:
- Show the **5 alert rules**:
  | Alert | Condition | Severity |
  |---|---|---|
  | High Error Rate | 5xx rate > 1% over 5m | Critical |
  | Latency Degradation | p99 > 2x baseline over 5m | Warning |
  | Checkout SLO Burn Rate | Error budget burning too fast | Critical |
  | CPU Saturation | Node CPU > 80% over 5m | Warning |
  | Memory Saturation | Node memory > 80% over 5m | Warning |
- Click into **High Error Rate** alert — show the PromQL expression, the dashboard deep-link annotation, and the notification routing
- "Every alert includes a deep-link to the relevant dashboard. When you get paged at 3 AM, one click takes you to the right view."

#### Notification Routing

**Navigation steps**:
1. Click **Alerting** in the left sidebar
2. Click **Notification policies**

**Demo talking points**:
- Show the routing tree:
  - Default → **Slack** (ensemble-slack contact point)
  - `severity=critical` → **PagerDuty** (continue=true, so Slack also fires)
  - `severity=warning` → **PagerDuty** (continue=true, so Slack also fires)
- "Every alert reaches at least two channels. No more fragmented alerting across three tools."

#### SLO Dashboard

**Navigation steps**:
1. Click **SLO** in the left sidebar (or navigate to **Alerts & IRM** → **SLO**)
2. Find the **Checkout Service Availability** SLO

**Demo talking points**:
- Show the SLO target: **99.9% availability** (0.1% error budget ≈ 43 min/month)
- Show the **error budget remaining** — "This is the number that tells you whether to ship features or fix reliability."
- Show the **burn rate** windows:
  - Fast burn (5m) — "Detects rapid degradation. During Black Friday, this would have fired within minutes."
  - Slow burn (1h) — "Detects gradual degradation. Catches the slow bleed that threshold alerts miss."
- "This is the capability that simply didn't exist at Ensemble. No SLOs, no error budgets, no burn-rate alerting. The Black Friday outage had early warning signals — there was just no system to detect them."

---

## Part 4: ROI Summary (10 minutes)

### MTTR Reduction

| Improvement | Estimated MTTR Savings |
|---|---|
| Cross-signal correlation (metric → log → trace in one click) | 30–60 min per P1 incident |
| SLO burn-rate alerting (early detection) | 15–30 min per P1 incident |
| Kubernetes-native visibility (HPA, pod events) | 15–20 min per infrastructure incident |
| Unified alerting (single escalation path) | 5–15 min per incident |
| **Total estimated MTTR reduction** | **65–125 min per major incident** |

> "If the Black Friday outage cost Ensemble 80–155 minutes of extended MTTR due to observability gaps, this solution eliminates the majority of that penalty."

### Tool Consolidation

| Current Tool | Annual Cost (Estimated) | Replaced By |
|---|---|---|
| InfluxDB + Telegraf (infrastructure, ops overhead) | $$ | Grafana Cloud Mimir + Alloy |
| Splunk (license + ingestion at scale) | $$$$ | Grafana Cloud Loki |
| New Relic (per-host APM, scales poorly with K8s) | $$$ | Grafana Cloud Tempo |
| **3 tools, 3 contracts, 3 skill sets** | **$$$$$$** | **1 platform, 1 contract, 1 skill set** |

### Operational Efficiency

- **One collector** (Alloy) instead of three agents (Telegraf, Splunk Forwarder, New Relic Agent)
- **One query language** (PromQL/LogQL/TraceQL) instead of three (InfluxQL, SPL, NRQL)
- **One on-call integration** (OnCall) instead of three alerting systems
- **One dashboard platform** instead of three separate UIs
- **Configuration as code** — entire observability stack is version-controlled and reproducible

### Net New Capabilities

These capabilities did not exist at Ensemble before:

1. **SLO/error budget tracking** — data-driven reliability decisions
2. **Cross-signal correlation** — metric → log → trace in one click
3. **Kubernetes-native observability** — pod lifecycle, HPA, scheduling events
4. **Multi-cloud unified view** — AKS and AWS with consistent labels, one dashboard
5. **Deployment event annotations** — correlate metric changes with deployments
6. **Scalable log ingestion** — no more Splunk saturation during peak events

### Closing

> "Ensemble doesn't need more tools. They need fewer tools that work together. Grafana Cloud replaces three siloed platforms with one unified observability stack — and adds capabilities that didn't exist before. The Black Friday outage was a symptom of fragmentation. This solution eliminates the fragmentation."

---

## Part 5: Buffer and Q&A (5 minutes)

Reserve 5 minutes for panel questions. Likely topics:

- Migration timeline and phased rollout approach (reference `docs/presentation/migration-roadmap.md`)
- Cost comparison details (reference `docs/presentation/cost-comparison.md`)
- How Alloy handles multi-cloud collection at scale
- SLO target selection rationale (why 99.9% for checkout)
- How this approach handles the CDN/edge layer gap

---

## Appendix: Quick Reference — Dashboard Deep-Links

| Dashboard | UID | Deep-Link Path |
|---|---|---|
| Executive Overview | `executive-overview` | `/d/executive-overview/executive-overview` |
| Service RED Metrics | `service-red-metrics` | `/d/service-red-metrics/service-red-metrics` |
| Infrastructure | `infrastructure` | `/d/infrastructure/infrastructure` |
| Black Friday Simulation | `black-friday-sim` | `/d/black-friday-sim/black-friday-sim` |
| Log Exploration | `log-exploration` | `/d/log-exploration/log-exploration` |
| Distributed Tracing | `distributed-tracing` | `/d/distributed-tracing/distributed-tracing` |

**Full URL pattern**: `https://<stack-slug>.grafana.net/d/<uid>/<uid>`

**Alerting**: Left sidebar → Alerting (bell icon) → Alert rules → Ensemble Alerts folder

**SLO**: Left sidebar → SLO (or Alerts & IRM → SLO) → Checkout Service Availability

**Explore (ad-hoc queries)**:
- Metrics: Left sidebar → Explore → Data source: `grafanacloud-prom`
- Logs: Left sidebar → Explore → Data source: `grafanacloud-logs`
- Traces: Left sidebar → Explore → Data source: `grafanacloud-traces`

---

## Pre-Demo Checklist

- [ ] Environment provisioned: `make all` completed successfully
- [ ] Verify services running: `make validate`
- [ ] Load test ready: `k6 run load-tests/normal.js` generating baseline traffic
- [ ] All 6 dashboards accessible in Grafana Cloud (check Ensemble Demo folder)
- [ ] Alert rules visible in Alerting → Alert rules → Ensemble Alerts
- [ ] SLO visible in SLO section
- [ ] Slack webhook configured and receiving test notifications
- [ ] Peak load test ready to trigger: `k6 run load-tests/peak.js`
- [ ] Degraded scenario ready: `k6 run load-tests/degraded.js`
- [ ] Browser tabs pre-opened for each dashboard (avoid navigation delays during demo)

---

*Document generated as part of the Ensemble Observability Architect engagement preparation. Validates: Requirements 8.1, 8.2, 8.7.*
