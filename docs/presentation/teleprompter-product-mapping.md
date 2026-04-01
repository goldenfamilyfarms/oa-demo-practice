# Teleprompter Script — Product Mapping (Gap → Solution)

> This script bridges the gap analysis into the proposed architecture. Each product is anchored to a specific pain point and a Black Friday moment.

---

## OPENING — FRAME THE SOLUTION

The proposed architecture replaces three siloed tools with one unified platform.

Every signal — metrics, logs, traces — flows through one collector, into one backend, queryable from one UI with native cross-signal correlation.

Let me walk through each component and connect it to the specific pain points we just discussed.

---

## MIMIR — UNIFIED METRICS

[SLIDE: product mapping table — highlight Mimir row]

Let me start with Mimir, because it's the foundation everything else builds on.

Mimir replaces InfluxDB. But it does more than InfluxDB ever could.

Today, Ensemble's metrics are split. InfluxDB has infrastructure metrics — CPU, memory, disk. New Relic has some application metrics, but in a proprietary format, in a separate tool. There's no single place to answer "is the checkout service slow because of application logic or because the node is out of memory?"

Mimir changes that. It's a horizontally scalable, long-term, Prometheus-compatible metrics backend. Every service exposes Prometheus metrics on a /metrics endpoint — request rate, error rate, latency histograms. Alloy scrapes them all into Mimir alongside infrastructure metrics.

One backend. One query language — PromQL. One data model.

[PAUSE]

Three things that matter for Ensemble specifically.

First — unified RED plus infrastructure metrics. The same PromQL query can correlate "checkout error rate is spiking" with "node CPU is at ninety percent" — because both live in Mimir. With InfluxDB plus New Relic, that correlation required manual timestamp matching across two UIs.

Second — horizontal scalability. InfluxDB is a single-node time-series database. During Black Friday at ten-x traffic, metric ingestion volume spikes proportionally. InfluxDB hits a ceiling. Mimir scales horizontally. It's the same backend that powers Grafana Cloud at scale. No ingestion bottleneck during peak events.

Third — long-term retention with a global view. Mimir supports multi-tenant, multi-cluster metrics with consistent labels. AKS primary and AWS secondary metrics land in the same Mimir instance with cluster labels. One dashboard, both environments. InfluxDB had no equivalent.

During the Black Friday outage, InfluxDB showed CPU climbing but couldn't answer which service was causing it or what the request error rate was. Mimir provides both answers from a single query.

---

## LOKI — SCALABLE LOGS

[SLIDE: highlight Loki row]

Loki replaces Splunk.

The core problem with Splunk isn't that it's bad at logs — it's good at logs. The problem is isolation and scale.

During Black Friday, Splunk throttled or dropped logs at ten-x volume. The critical payment error logs — the ones that would have explained the root cause — arrived late or were lost entirely. Logs became least reliable exactly when they were most needed.

Loki is designed for horizontal scalability. Ingestion scales with volume. No throttling, no dropped logs during traffic surges.

But the bigger win is correlation. Splunk logs are a dead end. You find an error log, and then what? You manually search New Relic for a trace that matches the timestamp. That's five to fifteen minutes per investigation.

With Loki, every log line includes a trace ID. Click it, and you're looking at the trace in Tempo. One click. Log to trace. That correlation was impossible with Splunk and New Relic.

And Loki is significantly cheaper per gigabyte than Splunk. Label-based indexing versus full-text indexing. For a retailer with Black Friday-scale log volume, that's a material cost difference.

---

## TEMPO — VENDOR-NEUTRAL TRACING

[SLIDE: highlight Tempo row]

Tempo replaces New Relic for distributed tracing.

New Relic uses proprietary instrumentation. That's vendor lock-in. Migration is costly. And per-host pricing scales poorly with Kubernetes — ephemeral pods and auto-scaling create unpredictable host counts.

Tempo is OpenTelemetry-native. OTel is the CNCF standard. You instrument once with the OTel SDK, and you can send traces to any compatible backend. If in three years Ensemble decides to move off Grafana Cloud, the instrumentation doesn't change. That's the opposite of the New Relic lock-in they're dealing with now.

But the real value is correlation. New Relic traces are siloed. You can see a trace, but you can't see the corresponding logs or the metric context. With Tempo, traces link to Loki logs via trace ID, and Mimir metrics link to Tempo traces via exemplars. Full cross-signal correlation in one UI.

During the Black Friday cascade, New Relic showed payment timeouts but couldn't correlate them with the database connection pool saturation visible in InfluxDB. Tempo plus Mimir exemplars would have shown that connection in one click.

---

## ALLOY — ONE COLLECTOR

[SLIDE: highlight Alloy row]

Alloy replaces three separate agents. Telegraf for InfluxDB. Splunk Universal Forwarder. New Relic Agent.

Three agents on every node. Three configs to maintain. Three upgrade cycles. Three things that can break independently.

Alloy is a single binary. It scrapes Prometheus metrics, collects Kubernetes logs, and receives OTLP traces. One agent, one config, one deployment.

The critical detail is consistent labeling. Today, InfluxDB uses "host," Splunk uses "source," New Relic uses "appName." Different label schemas across tools make automated correlation impossible.

Alloy injects consistent labels — cluster, namespace, service, environment — on all telemetry at the point of collection. Metrics, logs, and traces all share the same labels. That's what makes the cross-signal correlation possible downstream.

And Alloy deploys identically on AKS primary and AWS secondary. Same config file, same labels, same coverage. Zero drift between environments.

---

## ONCALL — UNIFIED ALERTING

[SLIDE: highlight OnCall row]

OnCall replaces three separate alerting systems. Kapacitor for InfluxDB. Splunk alerts. New Relic alerts.

During Black Friday, all three tools fired alerts independently. Duplicates. Contradictory severity levels. Different channels. Engineers received noise instead of signal.

Grafana Alerting provides a single alert rule engine across all data sources. OnCall handles escalation, deduplication, and routing. Every alert includes a dashboard deep-link — one click from the page to the investigation context.

Critical alerts go to PagerDuty and Slack. Warning alerts go to Slack. Every alert reaches at least two channels. One escalation path instead of three.

---

## SLO — NET NEW CAPABILITY

[SLIDE: highlight SLO row]

This one is different. SLO doesn't replace anything. It's a net new capability that didn't exist at Ensemble.

Today, all alerting is threshold-based. CPU greater than eighty percent. That's reactive. It fires after the problem is already happening.

Grafana Cloud SLO introduces error budget tracking and burn-rate alerting. The checkout service gets a ninety-nine point nine percent availability target. That's a zero point one percent error budget — roughly forty-three minutes per month.

Multi-window burn-rate alerting detects both fast burns — rapid degradation on a five-minute window — and slow burns — gradual degradation on a one-hour window.

During Black Friday, the outage had early warning signals. A gradual error rate increase. A slow latency climb. Threshold-based alerts missed them. A burn-rate alert on the checkout SLO would have fired fifteen to thirty minutes before the cascade became customer-visible.

That's fifteen to thirty minutes of lead time that didn't exist.

[PAUSE]

---

## TRANSITION TO ARCHITECTURE

So that's the product mapping. Each Grafana Cloud component maps directly to a specific gap we identified.

Mimir unifies metrics. Loki scales logs and adds trace correlation. Tempo provides vendor-neutral tracing with full cross-signal links. Alloy replaces three agents with one. OnCall unifies alerting. And SLO adds a capability that simply didn't exist before.

Now let me show you how these pieces fit together architecturally.

[TRANSITION TO PROPOSED ARCHITECTURE]
