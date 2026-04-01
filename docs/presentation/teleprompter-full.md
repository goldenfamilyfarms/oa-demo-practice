# Ensemble Observability — Complete Teleprompter Script

> Read naturally. Pause where marked [PAUSE]. Stage directions in [BRACKETS].
> Total runtime: ~45 min presentation + demo. Buffer 5-7 min for Q&A.
> Every technical feature callbacks to a specific Black Friday moment.
> This is one continuous narrative — crisis → diagnosis → blueprint → proof → resolution.

---

# ACT 1: THE CRISIS (5-7 min)

> Goal: Make them feel the pain. This is the "why should anyone care" moment.

---

## THE COLD OPEN

Thank you for the opportunity. I want to start with a story.

[PAUSE — set the tone]

It's Black Friday. Ensemble's biggest revenue day of the year. Traffic is surging — ten times normal volume. Customers are flooding the site. The checkout pipeline is under more pressure than it's ever seen.

And then the payment service starts failing.

[PAUSE]

Somewhere in the stack, a cascade is building. Database connection pools are saturating. Cart and checkout latency is climbing. Payment timeouts are propagating upstream. Error rates are spiking.

But here's the problem — nobody can see the full picture.

An engineer gets paged. They open InfluxDB. CPU is climbing on several nodes. Okay — but which service is causing it? InfluxDB doesn't know. It only has infrastructure metrics.

They switch to New Relic. Payment timeouts are showing up in the traces. But why? Is it the application? The database? The external payment gateway? New Relic can't correlate with the infrastructure metrics in InfluxDB.

They switch to Splunk to search for error logs. But Splunk is choking. Log volume has spiked ten-x with the traffic, and ingestion is lagging. The critical payment error logs — the ones that would explain the root cause — are delayed. Some may be lost entirely.

[PAUSE — let it land]

Three browser tabs. Three query languages. Three tools that can't talk to each other. And an engineer at two AM trying to mentally correlate timestamps across all three while the outage is getting worse.

That's not a monitoring problem. That's a fragmentation problem.

[PAUSE]

The estimated MTTR penalty from these observability gaps alone — eighty to one hundred fifty-five minutes. Not because the tools are bad individually. But because they can't work together.

Thirty to sixty minutes lost to context-switching across three UIs. Fifteen to thirty minutes of late detection because there's no SLO or burn-rate alerting — just static thresholds that fired too late. And an unknown risk from the multi-cloud blind spot — if traffic had failed over to AWS, the team would have had degraded or no visibility into the secondary environment.

That's the story of the Black Friday outage. Not a single service failure. A cascading failure made invisible by fragmented monitoring.

---

# ACT 2: THE DIAGNOSIS (3-5 min)

> Goal: Shift from emotion to analysis. You're the detective explaining why the crisis happened.

---

## THE OBSERVABILITY ROOT CAUSE

[PAUSE — shift to analytical tone]

So I spent time investigating Ensemble's monitoring posture. Not just what happened during Black Friday — but why the monitoring stack couldn't prevent it.

Ensemble runs three tools today. InfluxDB for infrastructure metrics. Splunk for logs. New Relic for APM and traces. Each one does its job in isolation. But none of them talk to each other.

I assessed coverage across thirteen observability domains. Six of those thirteen have zero coverage across all three tools.

[PAUSE — let that land]

No log-to-trace correlation. No cross-signal correlation. No SLO or error budget tracking. No CDN or edge visibility. No unified multi-cloud view. No deployment event tracking.

Six out of thirteen. Completely dark.

And the three domains that do have coverage — infrastructure metrics in InfluxDB, centralized logging in Splunk, distributed tracing in New Relic — each lives in a separate silo with no way to connect them.

---

## THE MELT PILLAR BREAKDOWN

Let me walk through what I found.

Metrics — fragmented. InfluxDB has infrastructure. New Relic has partial application metrics in a proprietary format. There's no single place to answer "is checkout slow because of the app or because the node is out of memory?" Kubernetes platform metrics — HPA scaling, pod lifecycle, scheduling failures — are completely invisible. No tool collects them.

Events — the weakest pillar. No systematic event collection at all. Kubernetes events, deployment events, scaling decisions — all invisible. This is the pillar most directly responsible for the inability to answer "what changed?" during the outage.

Logs — Splunk is the strongest pillar. But the value is limited because logs are isolated from everything else. No trace IDs in log entries. And during peak traffic, Splunk ingestion throttles or drops logs — exactly when you need them most.

Traces — New Relic provides tracing, but it's siloed. You can see a trace, but you can't see the corresponding logs or metric context. Traces terminate at the service boundary. Not all services are instrumented.

---

## THE THREE CRITICAL GAPS

[SLIDE: three critical gaps table if using slides]

Let me distill this to the three gaps that matter most.

First — no cross-signal correlation. Engineers cannot pivot from a metric spike to the related logs to the causal trace in one workflow. During Black Friday, that's thirty to sixty minutes of context-switching. The single largest contributor to slow resolution.

Second — no SLO or burn-rate alerting. All alerting is threshold-based. CPU greater than eighty percent. That misses gradual degradation — a slow burn in error rate that's consuming error budget at an unsustainable rate but hasn't crossed a static threshold. During Black Friday, there were early warning signals. There was just no system to detect them. Fifteen to thirty minutes of late detection.

Third — no unified multi-cloud view. AKS and AWS have inconsistent monitoring. If failover happens, the team may be flying blind in the secondary environment.

---

## THE THESIS

[PAUSE — this is the pivot point of the entire presentation]

The Black Friday outage wasn't caused by a lack of tools.

It was caused by a lack of integration.

Ensemble has three good tools that can't talk to each other. The cost of that fragmentation — in MTTR, in context-switching, in missed early warnings — far exceeds the licensing cost of any individual tool.

That's what we're going to fix.

---

# ACT 3: THE BLUEPRINT (5-7 min)

> Goal: Present the solution. Anchor every product to a Black Friday moment.

---

## GRAFANA IN THE BROADER LANDSCAPE

Before I get into the specific architecture, let me frame where this solution sits.

The industry has shifted. Five years ago, you picked a vendor — Datadog, New Relic, Splunk — and you were locked into their ecosystem. Proprietary agents, proprietary query languages, proprietary data formats. Ensemble is living that reality with three vendors that can't talk to each other.

The shift that's happened is OpenTelemetry. OTel is now the CNCF standard for instrumentation — vendor-neutral, open-source, supported by every major observability platform. You instrument once and send data anywhere. No lock-in.

Grafana Cloud sits at the intersection of two trends: open standards for data collection and a unified platform for storage and visualization. Mimir, Loki, and Tempo are all open-source projects with managed cloud offerings. You get the flexibility of open-source with the operational simplicity of a managed platform.

For Ensemble, this means: instrument with OTel today, and if in three years you decide to move off Grafana Cloud, your instrumentation doesn't change. That's the opposite of the New Relic lock-in they're dealing with now.

---

## THE PRODUCT MAPPING — ANCHORED TO BLACK FRIDAY

The proposed architecture replaces three siloed tools with one unified platform. Let me walk through each component and connect it to the specific pain points we just discussed.

---

### MIMIR — THE FOUNDATION

[SLIDE: product mapping table if using slides]

Let me start with Mimir, because it's the foundation everything else builds on.

Mimir replaces InfluxDB. But it does far more than InfluxDB ever could.

Remember the Black Friday scenario — InfluxDB showed CPU climbing, but couldn't answer which service was causing it or what the request error rate was. That's because InfluxDB only has infrastructure metrics. Application metrics live in New Relic, in a proprietary format, in a separate tool.

Mimir changes that. It's a horizontally scalable, Prometheus-compatible metrics backend. Every service exposes Prometheus metrics — request rate, error rate, latency histograms — and Alloy scrapes them all into Mimir alongside infrastructure metrics. One backend, one query language — PromQL — one data model.

Three things that matter for Ensemble specifically.

First — unified RED plus infrastructure metrics. The same PromQL query can correlate "checkout error rate is spiking" with "node CPU is at ninety percent" — because both live in Mimir. During Black Friday, that correlation required manual timestamp matching across two UIs. Now it's one query.

Second — horizontal scalability. InfluxDB is single-node. During Black Friday at ten-x traffic, it hits a ceiling. Mimir scales horizontally — it's the same backend powering Grafana Cloud at scale. No ingestion bottleneck during peak events.

Third — multi-cluster with consistent labels. AKS and AWS metrics land in the same Mimir instance with cluster labels. One dashboard, both environments. InfluxDB had no equivalent.

---

### LOKI — LOGS THAT CONNECT

Loki replaces Splunk.

Splunk isn't bad at logs — it's good at logs. The problem is isolation and scale.

During Black Friday, Splunk throttled or dropped logs at ten-x volume. The critical payment error logs arrived late or were lost. Logs became least reliable exactly when they were most needed.

Loki is designed for horizontal scalability. No throttling, no dropped logs during surges.

But the bigger win is correlation. Splunk logs are a dead end. You find an error log, then what? You manually search New Relic for a matching trace. Five to fifteen minutes per investigation.

With Loki, every log line includes a trace ID. Click it, and you're looking at the trace in Tempo. One click. Log to trace. That correlation was impossible with Splunk and New Relic.

---

### TEMPO — TRACES WITHOUT LOCK-IN

Tempo replaces New Relic for distributed tracing.

New Relic uses proprietary instrumentation. Vendor lock-in. Per-host pricing that scales poorly with Kubernetes ephemeral pods.

Tempo is OpenTelemetry-native. Instrument once, send anywhere. And traces link to Loki logs via trace ID, and Mimir metrics link to Tempo traces via exemplars. Full cross-signal correlation.

During the Black Friday cascade, New Relic showed payment timeouts but couldn't correlate them with the database saturation visible in InfluxDB. Tempo plus Mimir exemplars would have shown that connection in one click.

---

### ALLOY — ONE COLLECTOR INSTEAD OF THREE

Alloy replaces Telegraf, Splunk Forwarder, and New Relic Agent. Three agents on every node become one.

The critical detail is consistent labeling. Today, InfluxDB uses "host," Splunk uses "source," New Relic uses "appName." Different schemas make correlation impossible.

Alloy injects consistent labels — cluster, namespace, service, environment — on all telemetry at the point of collection. That's what makes cross-signal correlation possible downstream.

Identical configuration on AKS and AWS. Zero coverage drift.

---

### IRM — THE FULL INCIDENT LIFECYCLE

Grafana IRM replaces three separate alerting systems — Kapacitor, Splunk alerts, New Relic alerts.

During Black Friday, all three fired independently. Duplicates, contradictory severity, different channels. Noise instead of signal.

Grafana Alerting provides a single rule engine. OnCall handles escalation and deduplication. Every alert includes a dashboard deep-link — one click from the page to the investigation context.

And Grafana Cloud SLO — this is net new. It didn't exist at Ensemble. The checkout service gets a ninety-nine point nine percent availability target. Multi-window burn-rate alerting on five-minute and one-hour windows.

During Black Friday, a burn-rate alert would have fired fifteen to thirty minutes before the cascade became customer-visible. That's fifteen to thirty minutes of lead time that didn't exist.

---

## THE ARCHITECTURE

[SLIDE: proposed architecture diagram if using slides]

Here's how it all fits together.

Ensemble's infrastructure stays the same. What changes is how we observe it.

Alloy deploys as a DaemonSet on both clusters. Every service sends three signals — metrics, logs, traces. Alloy ships them to Grafana Cloud. Mimir for metrics. Loki for logs. Tempo for traces.

Three backends, but not three silos. Mimir metrics contain exemplars linking to Tempo traces. Loki logs contain trace IDs linking to Tempo spans. Tempo spans link back to Loki logs. Full round-trip correlation. One click at every pivot point.

Six dashboards provisioned via Terraform. Five alert rules. One SLO. OnCall routing to Slack and PagerDuty.

Everything provisioned from code. Dashboards, alerts, SLOs, notification channels — all Terraform. The entire environment rebuilds from a single make command. Reproducible, auditable, version-controlled.

---

## TRANSITION TO LIVE DEMO

[PAUSE — shift energy up]

That's the architecture on paper. Now let me show you what it actually looks like with real telemetry flowing.

I've built a mock version of Ensemble's platform — five Go microservices matching this architecture. Each one is instrumented with OpenTelemetry, exposes Prometheus metrics, and writes structured JSON logs with embedded trace IDs.

Everything runs locally via Docker Compose with Alloy as the single collector, shipping to a Grafana Cloud stack. I also have k6 load test scripts for normal traffic, a Black Friday surge, and a degraded scenario where payment starts failing.

Rather than just showing slides, I wanted to demonstrate what the consolidated stack actually looks like under pressure.

Let me switch to Grafana.

[SWITCH TO GRAFANA CLOUD — BEGIN LIVE DEMO]

---

# ACT 4: THE PROOF (20 min)

> Goal: Replay Black Friday with the right tools. Start calm, inject chaos, show correlation, land the SLO.
> Every demo moment callbacks to a specific Black Friday pain point.

---

## DEMO 1: EXECUTIVE OVERVIEW (3 min)

[TAB: Executive Overview dashboard]

This is the single pane of glass that didn't exist before.

[POINT: Total RPS panel]

Aggregate request rate across all services. One number.

[POINT: Error Rate % panel]

This is the number that matters. During Black Friday, this would have been the first signal. With the old stack, you'd have to check three tools to get this number.

[POINT: p50/p95/p99 latency panels]

p99 catches the tail latency affecting your most important customers. The ones completing checkout, entering payment details. These are the requests that matter most for revenue.

[POINT: Service Health Grid]

Green, yellow, red at a glance. No more opening three tools to answer "is anything broken?"

Let's drill into a specific service.

---

## DEMO 1b: MIMIR IN ACTION — EXPLORE (3 min)

[TAB: Explore — data source: grafanacloud-prom]

Everything you just saw on that dashboard is powered by Mimir. Let me show you what's happening underneath.

[TYPE QUERY: sum by (service) (rate(http_requests_total[5m]))]

One query, all services. Per-service request rate. With InfluxDB, you'd see node-level CPU. With New Relic, partial application metrics in a proprietary format. Mimir gives you both in PromQL.

[TYPE QUERY: error rate for payment]

This is the exact expression powering the error rate alert. It's also the SLI feeding the checkout SLO. Same metric, same backend, multiple consumers — alerts, dashboards, SLOs all reading from Mimir.

[TYPE QUERY: histogram_quantile p99]

p99 latency across every service in one query. You can immediately see which service is the bottleneck. During Black Friday, this would have pointed at payment within seconds. With InfluxDB, this query doesn't exist — it only has infrastructure metrics, not application latency histograms.

Mimir is what makes the dashboards, alerts, and SLOs possible. It's the single source of truth for all metrics — infrastructure and application — queryable in PromQL, scalable to any volume. InfluxDB couldn't do this because it was limited to infrastructure metrics in a separate silo.

---

## DEMO 2: SERVICE RED METRICS (3 min)

[TAB: Service RED Metrics dashboard]

[SELECT: payment from service dropdown]

This is the service that cascaded during Black Friday. Rate, errors, duration — the RED method — for the payment service.

[SELECT: cart-checkout]

Notice the dependency. When payment degrades, checkout follows. That cascade was invisible with the old stack because the metrics lived in different tools.

[CLICK: panel title → Explore]

Any dashboard panel is a starting point, not a dead end. One click opens the exact query in Explore where you can modify it — add filters, change the time range, compare services. The dashboard is the overview. Explore is the investigation.

---

## DEMO 3: BLACK FRIDAY SIMULATION — LIVE (5 min)

> This is the centerpiece. Do this live.

[PAUSE — build anticipation]

Now let me show you what happens when things go wrong. I'm going to simulate the Black Friday scenario live.

[TERMINAL 1]

```
make local-degrade
```

I've just restarted the payment service with a thirty percent error rate and two seconds of added latency. This simulates the payment gateway degradation that cascaded during Black Friday.

[TERMINAL 2]

```
make load-peak
```

And now I'm ramping traffic from baseline to ten-x. The Black Friday surge.

[TAB: Black Friday Simulation dashboard]

[POINT: traffic ramp climbing]

Watch the request rate climb. There's the surge.

[POINT: error rate spiking]

There it is. Errors climbing as payment starts failing.

[POINT: latency percentiles rising]

p99 is climbing because payment is adding two seconds to every request in the checkout path.

With the old stack, you'd see CPU climbing in InfluxDB, errors in New Relic, and maybe some delayed logs in Splunk — in three separate windows. Here it's all on one dashboard, updating in real time.

---

## DEMO 4: CROSS-SIGNAL CORRELATION (5 min)

> This is the "wow moment." Three correlation paths that were impossible with the old stack.

---

### PATH A — LOG TO TRACE (Loki → Tempo)

[TAB: Log Exploration dashboard or Explore → Loki]

These are the payment errors arriving in real time. In Splunk, during Black Friday, these would have been delayed or dropped.

[CLICK: an error log line]
[FIND: traceID field]
[CLICK: Tempo link]

One click. Log to trace. This is the correlation that was impossible with Splunk and New Relic.

[NOW IN TEMPO: trace waterfall]

You can see the full request path. Frontend, API gateway, cart-checkout, payment. The payment span is red — that's where the error is. And you can see the two-second latency I injected.

[CLICK: Logs icon on payment span]

And back to the logs for this specific trace. Full round-trip.

---

### PATH B — METRIC TO TRACE VIA EXEMPLARS (Mimir → Tempo)

[TAB: Service RED Metrics dashboard, payment selected]

[POINT: small dots on the latency or error rate graph]

See these dots? These are exemplars — individual trace IDs embedded in the metric data points. 

[CLICK: an exemplar dot]

Click one, and you jump from a metric spike directly to the exact request that caused it. No searching, no timestamp matching. Mimir stores the exemplar, Tempo has the trace.

This is the click that would have saved thirty minutes at two AM during Black Friday. Metric spike to root cause trace in one click.

---

### PATH C — GRAFANA CORRELATIONS

[TAB: Explore → grafanacloud-prom]

[RUN: a query showing the error spike]

[POINT: Correlations suggestions]

Grafana Correlations automatically suggests related signals. You're looking at a metric anomaly, and the platform says "here are the logs and traces that match this time window and service."

It's not just that the data is in one place — the platform actively connects the dots for you.

[PAUSE]

Three correlation paths. Log to trace. Metric to trace via exemplars. Auto-suggested correlations. With InfluxDB, Splunk, and New Relic — none of these exist. This is what cuts MTTR from hours to minutes.

---

## DEMO 5: GRAFANA IRM — SLO, ALERTING, INCIDENT RESPONSE (4 min)

> Frame this as the full incident lifecycle, not just alerting.

Everything I've shown so far is detection and investigation. But Ensemble's other problem was fragmented incident response — three alerting systems, no unified escalation, no coordinated workflow.

Grafana IRM solves the full lifecycle. SLOs define what "healthy" means. Alerting detects when it's not. OnCall routes the page. Incident manages the response.

[TAB: SLO page — Alerts & IRM → SLO]

[POINT: Checkout Service Availability SLO — 99.9% target]

Error budget is burning right now because of the payment failures we injected.

[POINT: burn rate]

The fast-burn window would have fired within minutes of the Black Friday degradation starting. That's fifteen to thirty minutes of early warning that didn't exist.

This is the SLO to alert to OnCall pipeline. SLO detects the burn, fires an alert, OnCall pages the right person with a deep-link to this dashboard. One workflow, not three.

[TAB: Alert Rules — Alerts & IRM → Alerting → Alert rules]

Five alert rules. Error rate, latency, CPU, memory, SLO burn rate.

[CLICK: High Error Rate alert]

Every alert includes a dashboard deep-link and the PromQL expression. When you get paged at three AM, one click takes you to the right view.

Notification routing — critical goes to PagerDuty and Slack. Warning goes to Slack. Every alert reaches at least two channels. Unified escalation that replaces Kapacitor, Splunk alerts, and New Relic alerts.

[TAB: OnCall if configured]

OnCall handles deduplication, grouping, and escalation. During Black Friday, three tools fired alerts independently — duplicates, contradictory severity, different channels. OnCall eliminates that noise.

Grafana IRM is the full incident lifecycle in one platform. Ensemble currently has none of this as a unified workflow.

---

# ACT 5: THE RECOVERY & FUTURE (5 min)

> Goal: Resolve the story. Show healing. Zoom out to roadmap and ROI.

---

## RECOVERY

[TERMINAL 1]

```
make local-recover
```

Payment service is back to normal. Watch the error rate drop on the dashboard.

[POINT: dashboard — errors declining, latency returning to baseline]

And the SLO error budget stops burning. This is the feedback loop that lets you make data-driven decisions about reliability.

---

## SYNTHETIC MONITORING — PROACTIVE DETECTION

Everything I've shown so far is reactive — we detect problems after they happen. Grafana Cloud Synthetic Monitoring closes the last gap: proactive detection before real users are affected.

The k6 load tests I've been running are the same engine that powers Synthetic Monitoring. In production, you'd configure scripted checks that continuously probe critical user journeys from multiple geographic locations.

For Ensemble, I'd set up three synthetic checks. Homepage availability — probe from five regions every sixty seconds. Checkout flow — scripted multi-step check. Payment endpoint — probe the external gateway from Ensemble's perspective.

If the checkout synthetic fails from US-East but passes from EU-West, you know it's a regional issue before a single customer complains. This is the CDN and edge visibility gap we identified — Ensemble has zero proactive monitoring today.

Synthetic results flow into the same dashboards, same alerting pipeline, same OnCall escalation. It's not a separate tool — it's another signal in the same platform.

---

## WHAT I'D DO WITH MORE TIME

If I had more time, there are three things I'd add.

First — full AKS plus AWS deployment. Right now this runs locally via Docker Compose. In production, Alloy deploys as a DaemonSet on both clusters with Kubernetes service discovery auto-detecting pods. The architecture is designed for it — I ran locally to keep the demo environment simple and reproducible.

Second — database-level observability. I'd add a PostgreSQL exporter feeding query-level metrics into Mimir. Slow queries, connection pool utilization, replication lag. Right now the services simulate DB latency, but with a real PostgreSQL instance and the Grafana PostgreSQL integration, you'd get query-level visibility that InfluxDB never provided.

Third — Grafana Cloud Synthetic Monitoring in production. I talked through the synthetic checks conceptually, but with more time I'd configure actual k6 checks running from Grafana Cloud's global probe network against deployed endpoints. That closes the CDN and edge gap completely.

---

## THE COST STORY

The ROI is dominated by one number — MTTR reduction.

Sixty-five to one hundred twenty-five minutes saved per major incident. Cross-signal correlation saves thirty to sixty. SLO burn-rate alerting saves fifteen to thirty. Kubernetes visibility saves fifteen to twenty. Unified alerting saves five to fifteen.

At any reasonable revenue-per-minute figure during peak traffic, that MTTR reduction alone justifies the migration.

Beyond MTTR — tool consolidation. Three vendors become one. Three contracts become one. Three agents per node become one. Three query languages become one ecosystem. Operational overhead drops from roughly one and a half to two FTEs maintaining three platforms to a fraction of that.

And you get capabilities that don't exist today at any price in the current stack. SLOs. Burn-rate alerting. Cross-signal correlation. Kubernetes event visibility.

---

## MIGRATION APPROACH

The migration is phased. No big bang.

Phase zero — deploy Alloy alongside existing agents. No disruption. Phase one — metrics migration, InfluxDB to Mimir. Parallel run, validate parity, then redirect. Phase two — logs, Splunk to Loki. Dual-ship, validate, cut over. Phase three — traces, New Relic to Tempo. Instrument with OTel, parallel run, remove NR agents. Phase four — unified alerting and SLO. Phase five — decommission legacy tools.

Twenty weeks total. Each phase delivers value independently. Rollback is always possible because legacy tools stay running until validation is complete.

---

## CLOSING

[PAUSE — final beat]

Ensemble doesn't need more tools. They need fewer tools that work together.

Grafana Cloud replaces three siloed platforms with one unified stack — and adds capabilities that didn't exist before. SLOs with burn-rate alerting. Cross-signal correlation with exemplars. Kubernetes-native visibility. Grafana IRM for the full incident lifecycle. Synthetic Monitoring for proactive detection.

The Black Friday outage cost an estimated eighty to one hundred fifty-five minutes of extended MTTR from observability gaps. This solution eliminates the majority of that penalty.

And with Synthetic Monitoring and SLO burn-rate alerts, the next Black Friday gets detected before customers notice.

[PAUSE]

Thank you. I'm happy to take questions.

---

# Q&A PREP — KEEP THESE IN YOUR HEAD

> Don't read these. Just know the short answers.

| Question | Short Answer |
|---|---|
| Mimir vs InfluxDB at scale? | InfluxDB is single-node. Mimir scales horizontally. Same backend powering Grafana Cloud. |
| Why Mimir over Thanos or Cortex? | Mimir is the evolution of Cortex. Better architecture, faster queries. Thanos requires sidecar per Prometheus. Mimir uses remote_write from Alloy — no Prometheus server needed at the edge. |
| Mimir long-term retention? | Object storage backend. Hot data in ingesters, compacted blocks in S3/GCS/Azure Blob. Configurable per-tenant. |
| Multi-cloud in Mimir? | Alloy on both clusters writes to same Mimir with cluster labels. One PromQL query spans both. |
| Migration timeline? | 20 weeks, 5 phases. Parallel run at every phase. No big bang. |
| Cost comparison? | MTTR reduction dominates. Loki cheaper than Splunk at scale. NR per-host pricing is a K8s anti-pattern. One agent instead of three drops ~1 FTE of ops overhead. |
| Why not keep New Relic? | Vendor lock-in, proprietary format, per-host pricing scales poorly with K8s. OTel is the standard. |
| Why 99.9% for checkout SLO? | 0.1% budget ≈ 43 min/month. Aggressive enough to catch degradation, realistic enough to not block deploys. Refine with real data. |
| Adaptive Metrics for cost control? | Automatically identifies unused and high-cardinality metrics. Keeps cost linear while traffic scales. Critical for Black Friday 10x spikes. |
| What is Grafana IRM? | Full incident lifecycle — SLO, Alerting, OnCall, Incident. Replaces three separate alerting systems. |
| CDN/edge gap? | Synthetic Monitoring probes from global locations. CDN metrics via Alloy or direct integration. |
