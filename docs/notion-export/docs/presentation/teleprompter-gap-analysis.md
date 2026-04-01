# Teleprompter Script — Gap Analysis & Current State Problems

> Read naturally. Short sentences. Pause where marked [PAUSE]. Reference slides/visuals where marked [SLIDE] or [POINT].

---

## OPENING — SET THE SCENE

I've spent time investigating Ensemble's infrastructure and monitoring posture.

What I found is a pattern I've seen at many large retailers.

Capable tools — deployed in isolation — creating blind spots that compound under pressure.

[PAUSE]

Ensemble runs three monitoring tools today. InfluxDB for infrastructure metrics. Splunk for logs. New Relic for APM and traces.

Each one does its job. But none of them talk to each other.

---

## THE FRAGMENTATION PROBLEM

[SLIDE: current architecture diagram]

Three tools means three UIs. Three query languages — InfluxQL, SPL, NRQL. Three mental models that an engineer has to juggle during every incident.

I assessed coverage across thirteen observability domains. Six of those thirteen have zero coverage across all three tools.

[PAUSE — let that land]

No log-to-trace correlation. No cross-signal correlation. No SLO or error budget tracking. No CDN or edge visibility. No unified multi-cloud view. No deployment event tracking.

Six out of thirteen. Completely dark.

And the three domains that do have coverage — infrastructure metrics, centralized logging, distributed tracing — each lives in a separate tool with no way to connect them.

---

## THE MELT PILLAR BREAKDOWN

Let me walk through what I found across each pillar.

Metrics. InfluxDB captures infrastructure — CPU, memory, disk. But it has no application-level visibility. New Relic has some application metrics, but in a proprietary format, siloed from infrastructure data. There's no single place to answer "is checkout slow because of the app or because the node is out of memory?"

Kubernetes platform metrics — HPA scaling, pod lifecycle, scheduling failures — are completely invisible. No tool collects them.

[PAUSE]

Events. This is the weakest pillar. Ensemble has no systematic event collection at all. Kubernetes events, deployment events, scaling decisions — all invisible. This is the pillar most directly responsible for the inability to answer "what changed?" during the Black Friday outage.

Logs. Splunk is the strongest pillar. It collects logs from all services. But the value is limited because logs are isolated from metrics and traces. There's no trace ID in the log entries. And during peak traffic, Splunk ingestion may throttle or drop logs — exactly when you need them most.

Traces. New Relic provides distributed tracing, but it's siloed. You can see a trace, but you can't see the corresponding logs or the metric context around it. Traces terminate at the service boundary — no visibility into the external payment gateway. And not all services are instrumented.

---

## THE BLACK FRIDAY OUTAGE

[PAUSE — shift tone, more serious]

Now let me connect these gaps to what actually happened.

Ensemble suffered a high-profile Black Friday outage. Extended downtime during peak traffic. Significant revenue loss. Reputational damage.

Here's what the failure cascade probably looked like.

[SLIDE: incident timeline or just speak through it]

Traffic surges to ten times normal. HPA scaling events fire — but they're invisible because no tool collects Kubernetes events.

Database connection pool starts to saturate. InfluxDB sees host-level CPU climbing, but it can't tell you which service is causing it.

Cart and checkout latency spikes. New Relic sees it — but there's no correlation to the database metrics in InfluxDB.

Payment service starts timing out. The cascade is underway. New Relic shows the timeouts, but there's no log correlation to understand why.

Error rate crosses a threshold. An alert fires — but in which tool? And is it the same alert that just fired in the other two tools? Nobody knows, because there's no unified alerting.

Engineers open three separate browser tabs. Three logins. Three query languages. They start manually matching timestamps across tools.

Meanwhile, Splunk is choking on log volume. The critical payment error logs — the ones that would explain the root cause — are delayed or dropped entirely.

[PAUSE]

Estimated MTTR penalty from these observability gaps alone: eighty to one hundred fifty-five minutes.

---

## THE THREE CRITICAL GAPS

[SLIDE: three critical gaps table]

Let me distill this down to the three gaps that matter most.

First — no cross-signal correlation. Engineers cannot pivot from a metric anomaly to the related logs to the causal trace in a single workflow. During Black Friday, this added thirty to sixty minutes of context-switching. This is the single largest contributor to slow incident resolution.

Second — no SLO or burn-rate alerting. All alerting today is threshold-based. CPU greater than eighty percent. That misses gradual degradation. A slow burn in error rate that hasn't crossed the threshold yet but is consuming error budget at an unsustainable rate. During Black Friday, there were early warning signals. There was just no system to detect them. That's fifteen to thirty minutes of late detection.

Third — no unified multi-cloud view. AKS primary and AWS secondary have inconsistent monitoring coverage. If traffic fails over to AWS, the team may have degraded or no visibility into the secondary environment. Failover could look successful while actually being broken — and nobody can see it.

---

## THE TRANSITION — SEGUE TO SOLUTION

[PAUSE — shift to forward-looking tone]

The Black Friday outage wasn't caused by a lack of tools.

It was caused by a lack of integration.

Ensemble has three good tools that can't talk to each other. The cost of that fragmentation — in MTTR, in context-switching, in missed early warnings — far exceeds the licensing cost of any individual tool.

That's what we're going to fix.

[TRANSITION TO PRODUCT MAPPING / PROPOSED ARCHITECTURE]
