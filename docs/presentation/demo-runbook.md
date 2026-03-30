# Ensemble Demo Runbook — Step-by-Step Execution Guide

> Condensed, command-first guide for the 60-minute OA Practical.
> Timing: ~28 min presentation (Mimir deep-dive + architecture) + ~25 min live demo (7 sections) + ~7 min Q&A/buffer.
> Run the pre-flight section the morning of the interview.

---

## PRE-FLIGHT (30 min before interview)

### 1. Start the environment

```bash
# LOCAL — build and start all services + Alloy
make local-up
```

Expected: 6 containers running. Health check output shows all ports returning 200.

### 2. Verify telemetry is flowing

```bash
# LOCAL — check Alloy is healthy
curl http://localhost:12345/ready

# LOCAL — check a service exposes metrics
curl -s http://localhost:8080/metrics | head -5

# LOCAL — check services respond
for port in 8080 8081 8082 8083 8084; do
  echo "Port $port: $(curl -s -o /dev/null -w '%{http_code}' http://localhost:$port/healthz)"
done
```

### 3. Generate baseline data (run this and leave it going)

```bash
# LOCAL — steady-state traffic, ~10 min
make load-normal
```

This populates dashboards with data so they're not empty when you open them.

### 4. Pre-open browser tabs

Open these tabs in order (replace `<stack>` with your Grafana Cloud stack slug):

1. `https://<stack>.grafana.net/d/executive-overview` — Executive Overview
2. `https://<stack>.grafana.net/d/service-red-metrics` — Service RED
3. `https://<stack>.grafana.net/d/infrastructure` — Infrastructure
4. `https://<stack>.grafana.net/d/black-friday-sim` — Black Friday Sim
5. `https://<stack>.grafana.net/d/log-exploration` — Log Exploration
6. `https://<stack>.grafana.net/d/distributed-tracing` — Distributed Tracing
7. `https://<stack>.grafana.net/alerting/list` — Alert Rules
8. `https://<stack>.grafana.net/a/grafana-slo-app` — SLO
9. `https://<stack>.grafana.net/explore` — Explore (for Mimir PromQL demo, pre-select `grafanacloud-prom` data source)

### 5. Pre-stage terminal windows

- Terminal 1: ready for `make local-degrade`
- Terminal 2: ready for `make load-peak`
- Terminal 3: `docker compose logs -f payment` (to show live logs if needed)

---

## PRESENTATION (30 min)

### Part 1: Current State Problems (~10 min)

**Talk track:**

> "I've spent time investigating Ensemble's infrastructure and monitoring posture. What I found is a pattern common at large retailers — capable tools deployed in isolation, creating blind spots that compound under pressure."

Key points to hit:

- Three tools, zero integration: InfluxDB (infra metrics), Splunk (logs), New Relic (APM)
- Three UIs, three query languages, three mental models during every incident
- 6 of 13 observability domains have zero coverage across all three tools
- The Black Friday outage was a cascading failure made invisible by fragmented monitoring
- Estimated MTTR penalty: 80–155 minutes from observability gaps alone

**The three critical gaps:**

| Gap | Impact |
|---|---|
| No cross-signal correlation | +30–60 min MTTR per incident |
| No SLO/burn-rate alerting | +15–30 min late detection |
| No unified multi-cloud view | Blind failover risk |

**Transition line:**

> "The outage wasn't caused by a lack of tools. It was caused by a lack of integration. That's what we're going to fix."

### Part 2: Where Grafana Fits in the Broader Ecosystem (~2 min)

**This is required by the interview format. Don't skip it.**

**Talk track:**

> "Before I get into the specific architecture, let me frame where this solution sits in the broader observability landscape.
>
> The industry has shifted. Five years ago, you picked a vendor — Datadog, New Relic, Splunk — and you were locked into their ecosystem. Proprietary agents, proprietary query languages, proprietary data formats. Ensemble is living that reality with three vendors that can't talk to each other.
>
> The shift that's happened is OpenTelemetry. OTel is now the CNCF standard for instrumentation — vendor-neutral, open-source, supported by every major observability platform. It means you instrument once and send data anywhere. No lock-in.
>
> Grafana Cloud sits at the intersection of two trends: open standards for data collection (OTel, Prometheus) and a unified platform for storage and visualization. Mimir, Loki, and Tempo are all open-source projects with managed cloud offerings. You get the flexibility of open-source with the operational simplicity of a managed platform.
>
> For Ensemble, this means: instrument with OTel today, and if in three years you decide to move off Grafana Cloud, your instrumentation doesn't change. That's the opposite of the New Relic lock-in they're dealing with now."

### Part 3: Proposed Architecture (~6 min)

**Talk track:**

> "The proposed architecture replaces three siloed tools with one unified platform. Every signal — metrics, logs, traces — flows through one collector, into one backend, queryable from one UI with native cross-signal correlation."

Walk through the product mapping (lead with Mimir):

| Grafana Product | Replaces | Pain Point Solved |
|---|---|---|
| **Mimir** | **InfluxDB** | **Unified infra + app metrics in one backend, PromQL, horizontally scalable, long-term storage** |
| Loki | Splunk | Scalable logs with trace correlation |
| Tempo | New Relic | Open-standard traces, no vendor lock-in |
| Alloy | 3 separate agents | Single collector, consistent labels |
| OnCall | 3 alerting systems | Unified escalation |
| SLO | Nothing (new) | Error budgets, burn-rate alerting |
| **IRM** | **Fragmented incident workflow** | **Full lifecycle: SLO → Alert → OnCall → Incident** |
| **k6 / Synthetic Monitoring** | **Nothing (CDN/edge gap)** | **Proactive checks from global probes before real users are affected** |

**Mimir deep-dive talking points (spend 2 min here):**

> "Let me spend a moment on Mimir because it's the foundation everything else builds on. Today, Ensemble's metrics are split: InfluxDB has infrastructure metrics — CPU, memory, disk — but no application-level visibility. New Relic has some application metrics but in a proprietary format, siloed from infrastructure data. There's no single place to answer 'is the checkout service slow because of application logic or because the node is out of memory?'
>
> Mimir changes that. It's a horizontally scalable, long-term Prometheus-compatible metrics backend. Every service exposes Prometheus metrics on `/metrics` — request rate, error rate, latency histograms — and Alloy scrapes them all into Mimir alongside infrastructure metrics. One backend, one query language — PromQL — one data model.
>
> Three things that matter for Ensemble specifically:
>
> 1. **Unified RED + infrastructure metrics** — the same PromQL query can correlate 'checkout error rate is spiking' with 'node CPU is at 90%' because both live in Mimir. With InfluxDB + New Relic, that correlation required manual timestamp matching across two UIs.
>
> 2. **Horizontal scalability** — InfluxDB is a single-node time-series database. During Black Friday at 10x traffic, metric ingestion volume spikes proportionally. Mimir scales horizontally — it's the same backend that powers Grafana Cloud at scale. No ingestion bottleneck during peak events.
>
> 3. **Long-term retention with global view** — Mimir supports multi-tenant, multi-cluster metrics with consistent labels. AKS primary and AWS secondary metrics land in the same Mimir instance with `cluster` labels. One dashboard, both environments. InfluxDB had no equivalent."

### Part 4: Environment Preface (~2 min)

**Talk track:**

> "For this demo, I built a mock version of Ensemble's platform — five Go microservices matching the architecture we discussed. Each is instrumented with OpenTelemetry for traces, exposes Prometheus metrics, and writes structured JSON logs with embedded trace IDs.
>
> Everything runs locally via Docker Compose with Grafana Alloy as the single collector — scraping metrics, receiving OTLP traces, and tailing container logs. Alloy ships all three signals to a Grafana Cloud stack. Dashboards, alerts, SLOs, and notification channels are all provisioned via Terraform.
>
> I also have k6 load test scripts for normal traffic, a Black Friday surge, and a degraded scenario where the payment service starts failing. Rather than just showing slides, I wanted to demonstrate what the consolidated stack actually looks like with real telemetry flowing."

---

## LIVE DEMO (20 min)

### Demo 1: Executive Overview (3 min)

**Tab:** Executive Overview dashboard

**Talk track:**
- "This is the single pane of glass that didn't exist before."
- Point to Total RPS — "Aggregate request rate across all services."
- Point to Error Rate % — "This is the number that matters. During Black Friday, this would have been the first signal."
- Point to p50/p95/p99 latency — "p99 catches the tail latency affecting your most important customers."
- Point to Service Health Grid — "Green/yellow/red at a glance. No more opening three tools to answer 'is anything broken?'"

**Transition:** "Let's drill into a specific service."

### Demo 1b: Mimir in Action — Explore PromQL (3 min)

**Tab:** Explore (left sidebar → Explore → data source: `grafanacloud-prom`)

This is where you show Mimir directly. The dashboards use Mimir under the hood, but Explore makes it explicit.

**Talk track:**

> "Everything you just saw on that dashboard is powered by Mimir. Let me show you what's happening underneath."

**Live PromQL queries to run in Explore:**

Query 1 — Per-service request rate:
```promql
sum by (service) (rate(http_requests_total[5m]))
```
> "One query, all services. With InfluxDB, you'd see node-level CPU. With New Relic, you'd see partial application metrics in a proprietary format. Mimir gives you both in PromQL."

Query 2 — Error rate for payment service:
```promql
sum(rate(http_requests_total{service="payment", status=~"5.."}[5m]))
/
sum(rate(http_requests_total{service="payment"}[5m]))
```
> "This is the exact expression powering the error rate alert. It's also the SLI feeding the checkout SLO. Same metric, same backend, multiple consumers — alerts, dashboards, SLOs all reading from Mimir."

Query 3 — Compare services side by side:
```promql
histogram_quantile(0.99, sum by (service, le) (rate(http_request_duration_seconds_bucket[5m])))
```
> "p99 latency across every service in one query. You can immediately see which service is the bottleneck. During Black Friday, this would have pointed at payment within seconds. With InfluxDB, this query doesn't exist — it only has infrastructure metrics, not application latency histograms."

**Key point to land:**

> "Mimir is what makes the dashboards, alerts, and SLOs possible. It's the single source of truth for all metrics — infrastructure and application — queryable in PromQL, scalable to any volume, and shared across every visualization and alert rule in the platform. InfluxDB couldn't do this because it was limited to infrastructure metrics in a separate silo."

**Transition:** "Now let me show the RED metrics dashboard that's built on top of these Mimir queries."

### Demo 2: Service RED Metrics + Dashboard Drill-Down (3 min)

**Tab:** Service RED Metrics dashboard

**Talk track:**
- Select **payment** from the service dropdown — "This is the service that cascaded during Black Friday."
- Show Rate, Errors, Duration panels
- Switch to **cart-checkout** — "Notice the dependency. When payment degrades, checkout follows."

**Show dashboard → Explore drill-down (30 sec):**
- Click the panel title on the Error Rate panel → select **Explore**
- "Any dashboard panel is a starting point, not a dead end. One click opens the exact query in Explore where you can modify it ad-hoc — add filters, change the time range, compare services. The dashboard is the overview, Explore is the investigation."

**Transition:** "Now let me show you what happens when things go wrong. I'm going to simulate the Black Friday scenario live."

### Demo 3: Black Friday Simulation — LIVE (5 min)

This is the centerpiece. Do this live.

**Step 1 — Inject payment failures:**

```bash
# Terminal 1 — LOCAL
make local-degrade
```

> "I've just restarted the payment service with a 30% error rate and 2 seconds of added latency. This simulates the payment gateway degradation that cascaded during Black Friday."

**Step 2 — Start peak traffic:**

```bash
# Terminal 2 — LOCAL
make load-peak
```

> "And now I'm ramping traffic from baseline to 10x — the Black Friday surge."

**Step 3 — Watch it unfold on the Black Friday Simulation dashboard:**

**Tab:** Black Friday Simulation dashboard

- Point to traffic ramp climbing
- Point to error rate spiking — "There it is. Errors climbing as payment starts failing."
- Point to latency percentiles rising — "p99 is climbing because payment is adding 2 seconds to every request in the checkout path."

> "With the old stack, you'd see CPU climbing in InfluxDB, errors in New Relic, and maybe some delayed logs in Splunk — in three separate windows. Here it's all on one dashboard."

### Demo 4: Cross-Signal Correlation — Logs, Traces, Exemplars (5 min)

This is the "wow moment." You're showing three correlation paths that were impossible with the old stack.

**Path A — Log → Trace (Loki → Tempo)**

**Tab:** Log Exploration dashboard (or Explore → Loki)

**Talk track:**
- Show error logs filtering in — `{service="payment", level="error"}`
- "These are the payment errors arriving in real time. In Splunk, during Black Friday, these would have been delayed or dropped."
- Click on an error log line
- Find the `trace_id` field
- Click the Tempo link

> "One click. Log to trace. This is the correlation that was impossible with Splunk and New Relic."

**Tab:** Now in Tempo, showing the trace waterfall

- "You can see the full request path: frontend → api-gateway → cart-checkout → payment. The payment span is red — that's where the error is. And you can see the 2-second latency I injected."
- Click the Logs icon on the payment span — "And back to the logs for this specific trace. Full round-trip."

**Path B — Metric → Trace via Exemplars (Mimir → Tempo)**

**Tab:** Switch back to Service RED Metrics dashboard, payment service selected

- Look for small dots/diamonds on the latency or error rate graph — these are exemplars
- Click an exemplar dot
- It opens the linked trace directly in Tempo

> "These dots are exemplars — individual trace IDs embedded in the metric data points. Click one, and you jump from a metric spike directly to the exact request that caused it. No searching, no timestamp matching. Mimir stores the exemplar, Tempo has the trace."

**Path C — Grafana Correlations (auto-suggested links)**

**Tab:** Explore → select `grafanacloud-prom` data source

- Run a query that shows the error spike
- Look for the **Correlations** suggestions in the query results (Grafana auto-suggests related Loki/Tempo queries)
- Click a suggested correlation

> "Grafana Correlations automatically suggests related signals. You're looking at a metric anomaly, and the platform says 'here are the logs and traces that match this time window and service.' It's not just that the data is in one place — the platform actively connects the dots for you."

**Key line to land:**

> "Three correlation paths: log to trace, metric to trace via exemplars, and auto-suggested correlations. With InfluxDB, Splunk, and New Relic, none of these exist. This is what cuts MTTR from hours to minutes."

### Demo 5: Grafana IRM — SLO, Alerting, and Incident Response (4 min)

**Frame this as Grafana IRM, not just alerting. IRM = Incident Response & Management.**

**Talk track opener:**

> "Everything I've shown so far is detection and investigation. But Ensemble's other problem was fragmented incident response — three alerting systems, no unified escalation, no coordinated workflow. Grafana IRM solves the full lifecycle: SLOs define what 'healthy' means, Alerting detects when it's not, OnCall routes the page, and Incident manages the response."

**Tab:** SLO page (Alerts & IRM → SLO)

- Show the Checkout Service Availability SLO — 99.9% target
- "Error budget is burning right now because of the payment failures we injected."
- Show the burn rate — "The fast-burn window would have fired within minutes of the Black Friday degradation starting. That's 15–30 minutes of early warning that didn't exist."
- "This is the SLO → Alert → OnCall pipeline. SLO detects the burn, fires an alert, OnCall pages the right person with a deep-link to this dashboard. One workflow, not three."

**Tab:** Alert Rules (Alerts & IRM → Alerting → Alert rules)

- Show the 5 alert rules briefly
- Click into High Error Rate — show the PromQL, the dashboard deep-link annotation
- "Every alert includes a link to the relevant dashboard. One click from page to context."
- Point out the notification routing: "Critical goes to PagerDuty AND Slack. Warning goes to Slack. Every alert reaches at least two channels — unified escalation that replaces Kapacitor, Splunk alerts, and New Relic alerts."

**Tab:** OnCall (Alerts & IRM → OnCall) — if configured

- Show the escalation chain briefly
- "OnCall handles deduplication, grouping, and escalation. During Black Friday, three tools fired alerts independently — duplicates, contradictory severity, different channels. OnCall eliminates that noise."

**Key IRM framing line:**

> "Grafana IRM is the full incident lifecycle in one platform: SLOs define reliability targets, Alerting detects violations, OnCall pages the right person, and the incident timeline captures what happened. Ensemble currently has none of this as a unified workflow."

### Demo 6: Recovery (2 min)

```bash
# Terminal 1 — LOCAL
make local-recover
```

> "Payment service is back to normal. Watch the error rate drop on the dashboard."

Point to the dashboard — errors declining, latency returning to baseline.

> "And the SLO error budget stops burning. This is the feedback loop that lets you make data-driven decisions about reliability."

### Demo 7: k6 and Synthetic Monitoring — Proactive Detection (2 min)

**This can be a talk-through rather than a live demo — reference the k6 scripts you already have running.**

**Talk track:**

> "Everything I've shown so far is reactive — we detect problems after they happen. Grafana Cloud Synthetic Monitoring closes the last gap: proactive detection before real users are affected.
>
> The k6 load tests I've been running are the same engine that powers Grafana Cloud Synthetic Monitoring. In production, you'd configure scripted checks that continuously probe the critical user journeys — browse products, add to cart, complete checkout — from multiple geographic locations.
>
> For Ensemble, I'd set up three synthetic checks:
> 1. **Homepage availability** — probe from 5 regions every 60 seconds
> 2. **Checkout flow** — scripted multi-step check: browse → add to cart → checkout
> 3. **Payment endpoint** — probe the external payment gateway from Ensemble's perspective
>
> If the checkout synthetic fails from US-East but passes from EU-West, you know it's a regional issue before a single customer complains. This is the CDN/edge visibility gap we identified — Ensemble has zero proactive monitoring today.
>
> Synthetic results flow into the same Grafana dashboards, same alerting pipeline, same OnCall escalation. It's not a separate tool — it's another signal in the same platform."

**If the interviewer asks for more detail:**

> "k6 is Grafana-native — it's the same tool I used to generate the load test traffic you've been seeing. The difference is that Synthetic Monitoring runs k6 scripts continuously from Grafana Cloud's global probe network, not from your laptop. Same scripting language, same metrics format, integrated into the same stack."

---

## WHAT I'D DO WITH MORE TIME (mention during closing or Q&A)

**The interview doc explicitly says: "Be sure to point out what you would have done differently with more time or resources." Have this ready.**

> "If I had more time, there are three things I'd add:
>
> 1. **Full AKS + AWS deployment** — right now this runs locally via Docker Compose. In production, Alloy deploys as a DaemonSet on both clusters with Kubernetes service discovery auto-detecting pods. The architecture is designed for it — I just ran locally to keep the demo environment simple and reproducible.
>
> 2. **Database-level observability** — I'd add a PostgreSQL exporter feeding query-level metrics into Mimir: slow queries, connection pool utilization, replication lag. Right now the services simulate DB latency, but with a real PostgreSQL instance and the Grafana PostgreSQL integration, you'd get query-level visibility that InfluxDB never provided.
>
> 3. **Grafana Cloud Synthetic Monitoring in production** — I talked through the synthetic checks conceptually, but with more time I'd configure actual k6 synthetic checks running from Grafana Cloud's global probe network against the deployed endpoints. That closes the CDN/edge gap completely with real proactive monitoring."

---

## AUDIENCE ADAPTATION NOTES

**The panel may include VP Infrastructure, Head of Observability, SRE, Developer, or others. Read the room and adjust.**

| If the audience is... | Emphasize... | Dial down... |
|---|---|---|
| VP Infrastructure / executive | Business impact: MTTR reduction ($), tool consolidation (3→1), risk reduction (Black Friday). Error budget as a management tool. | Deep PromQL queries, Alloy config details |
| Head of Observability | Architecture decisions: why Mimir over alternatives, Alloy as unified collector, migration phasing, Adaptive Metrics for cost control | Revenue numbers, basic "what is an SLO" explanations |
| SRE | SLO burn-rate mechanics, PromQL expressions, alert rule design, OnCall escalation, exemplars, Explore workflow | High-level business framing |
| Developer | OTel SDK instrumentation, structured logging with trace IDs, how traces propagate across services, Tempo service maps | Infrastructure scaling, vendor contract details |
| Mixed audience | Lead with business impact, show the demo visually, keep PromQL to 1-2 queries, let the technical people ask follow-ups | Don't go deep on any one area — breadth over depth |

---

## CLOSING (2 min)

**Talk track:**

> "Ensemble doesn't need more tools. They need fewer tools that work together. Grafana Cloud replaces three siloed platforms with one unified stack — and adds capabilities that didn't exist before: SLOs with burn-rate alerting, cross-signal correlation with exemplars, Kubernetes-native visibility, Grafana IRM for the full incident lifecycle, and Synthetic Monitoring for proactive detection.
>
> The Black Friday outage cost an estimated 80–155 minutes of extended MTTR from observability gaps. This solution eliminates the majority of that penalty — and with Synthetic Monitoring and SLO burn-rate alerts, the next Black Friday gets detected before customers notice."

---

## Q&A PREP — Likely Questions

| Question | Short Answer |
|---|---|
| **How does Mimir compare to InfluxDB at scale?** | InfluxDB is single-node, vertical scaling only. Mimir is horizontally scalable — it shards data across ingesters and compactors. At Black Friday 10x volume, InfluxDB hits a ceiling. Mimir just adds capacity. It's the same backend powering Grafana Cloud for thousands of tenants. |
| **Why Mimir over Thanos or Cortex?** | Mimir is the evolution of Cortex — same team, better architecture. Split compactor, native multi-tenancy, faster query performance. Thanos requires sidecar per Prometheus instance and object storage coupling. Mimir is a cleaner deployment model with remote_write from Alloy — no Prometheus server needed at the edge. |
| **How does Mimir handle long-term retention?** | Configurable per-tenant retention. Object storage backend (S3/GCS/Azure Blob) for long-term. Hot data in ingesters for fast queries, compacted blocks in object storage for historical. Ensemble could keep 13 months for capacity planning without the cost explosion Splunk has for log retention. |
| **Can Mimir handle Ensemble's multi-cloud topology?** | Yes — Alloy on both clusters writes to the same Mimir instance with `cluster` labels. One PromQL query spans both environments. `sum by (cluster, service) (rate(http_requests_total[5m]))` gives you AKS vs AWS side by side. InfluxDB had no equivalent. |
| **What about the existing InfluxDB data during migration?** | Parallel run. Alloy writes to Mimir while Telegraf continues writing to InfluxDB. Validate metric parity using Grafana dashboards pointed at both data sources. Once parity is confirmed, decommission Telegraf + InfluxDB. Historical InfluxDB data can be exported via CSV/line protocol if needed. |
| Migration timeline? | Phased: parallel run Alloy alongside existing agents → validate parity → decommission one tool at a time. 3–6 months. |
| Cost comparison? | Consolidating 3 vendors into 1 reduces licensing, ops overhead, and skill fragmentation. Loki is significantly cheaper than Splunk at scale. Mimir on Grafana Cloud is usage-based (active series) vs InfluxDB's infrastructure cost. |
| Why not keep New Relic for APM? | Vendor lock-in on trace format, per-host pricing scales poorly with K8s ephemeral pods. OTel is the industry standard. |
| Why 99.9% for the checkout SLO? | 0.1% error budget ≈ 43 min/month. Aggressive enough to catch degradation early, realistic enough to not block all deployments. Refine with Ensemble's actual traffic data. |
| CDN/edge gap? | Grafana Cloud Synthetic Monitoring (k6) probes edge endpoints. CDN metrics can be ingested via Alloy or direct integration depending on provider. |
| How does Alloy handle scale? | DaemonSet per node, auto-discovers pods. Horizontal scaling is handled by the node count. Alloy itself is lightweight — single binary, low memory footprint. |
| **How do you control metrics cost as Ensemble scales?** | Grafana Cloud Adaptive Metrics automatically identifies unused and high-cardinality metrics and recommends aggregation rules. You keep the metrics that matter, drop the ones nobody queries. This is critical for Ensemble — during Black Friday at 10x traffic, metric cardinality explodes. Adaptive Metrics keeps cost linear while traffic scales exponentially. |
| **How does Synthetic Monitoring fit into the architecture?** | Grafana Cloud Synthetic Monitoring runs k6 scripts from global probe locations on a schedule. For Ensemble: homepage check every 60s from 5 regions, scripted checkout flow every 5 min, payment endpoint probe. Results flow into the same dashboards and alerting pipeline. It's the proactive layer that catches issues before real users are affected — the CDN/edge gap we identified. |
| **What is Grafana IRM?** | Incident Response & Management — the umbrella that includes OnCall (paging/escalation), SLO (reliability targets), Alerting (detection), and Incident (timeline/coordination). It's the full incident lifecycle in one platform. Ensemble currently has three separate alerting systems with no unified workflow. IRM replaces all of them. |
| **Can k6 replace Ensemble's existing load testing?** | k6 is both a load testing tool and the engine behind Synthetic Monitoring. The same scripts I used for the Black Friday simulation can run as continuous synthetic checks in Grafana Cloud. Ensemble gets load testing and proactive monitoring from one tool, integrated into the same observability stack. |

---

## EMERGENCY FALLBACKS

| Problem | Fix |
|---|---|
| Services won't start | `docker compose down ; docker compose up --build -d` — full rebuild |
| No data in dashboards | Check Alloy: `curl http://localhost:12345/ready` — verify .env credentials are correct |
| k6 not installed | `brew install k6` (macOS) or `choco install k6` (Windows) or download from k6.io |
| Dashboard shows "No data" | Check time range (top right) — set to "Last 15 minutes". Verify data source is `grafanacloud-prom` / `grafanacloud-logs` / `grafanacloud-traces` |
| Payment degrade not working | Verify: `docker compose ps payment` — should show running. Check `docker compose logs payment --tail 20` for ERROR_RATE in startup log |
| Alloy not shipping data | `docker compose logs alloy --tail 50` — look for auth errors or connection refused |
