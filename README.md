# Case SLA Manager

Service Cloud solution that automatically prioritizes incoming Cases, calculates SLA targets based on configurable business rules, and escalates at-risk cases asynchronously. Includes a real-time monitoring dashboard where support agents see open cases ranked by risk, color-coded by SLA status.

Built as a portfolio project demonstrating Service Cloud development with externalized configuration (Custom Metadata Types), two asynchronous Apex patterns working together (Batchable + Queueable), and a deliberate separation between *calculating* status and *acting* on it.

## What it does

- **Prioritizes** every new Case automatically, scoring it by account tier, case priority, and critical keywords in the subject/description
- **Calculates an SLA target** at creation time, with the deadline driven by the account tier (higher tiers get tighter SLAs)
- **Tracks SLA status in real time** via a formula field (On Track / At Risk / Breached)
- **Escalates at-risk and breached cases** asynchronously, decoupled from the evaluation scan
- **Surfaces everything** in a dashboard ordered by priority score, with color-coded SLA badges

## Architecture

Uses the standard `Case` object, extended with custom fields:

| Field | Type | Purpose |
|-------|------|---------|
| `Priority_Score__c` | Number | Calculated priority (tier weight + priority bonus + keyword bonus) |
| `SLA_Target__c` | Date/Time | Resolution deadline, set at creation based on tier |
| `SLA_Status__c` | Picklist | Official status, maintained by the evaluation batch (drives action) |
| `SLA_Status_Live__c` | Formula (Text) | Real-time status for display (calculated on read) |
| `Is_Escalated__c` | Checkbox | Marks cases that have been escalated |

### Configuration as data: Custom Metadata

Prioritization rules live in a `SLA_Configuration__mdt` Custom Metadata Type, not in code. Each record maps an account tier to its priority weight, SLA hours, and critical keywords. An admin can retune the business rules — change Gold's SLA from 12h to 8h, add a new critical keyword — with no code change and no deployment. Because Custom Metadata is deployable, the configuration travels between orgs alongside the code.

### Components

**`CasePrioritizationService`** — Computes priority score and SLA target. Reads the Custom Metadata once per transaction (cached), so processing 1 or 200 cases costs the same metadata access. Runs in the trigger's `before insert` context, setting fields on the record directly with no extra DML.

**`CaseTriggerHandler` / `CaseTrigger`** — TriggerHandler pattern (shared base class reused across projects). The trigger is a single line; logic lives in the testable handler.

**`SlaEvaluationBatch`** — Scheduled batch that scans open cases, recalculates the official `SLA_Status__c`, and identifies which cases need escalation. Uses millisecond arithmetic (`getTime()`) for precise, timezone-safe SLA window calculation.

**`CaseEscalationQueueable`** — Handles escalation asynchronously, enqueued by the batch. Separating escalation into a Queueable keeps the batch focused on scanning and makes the escalation unit independently chainable and callout-ready.

**`SlaEvaluationScheduler`** — CRON wrapper for the batch.

**`CaseSlaController` / `caseSlaDashboard`** — `with sharing` controller feeding an LWC dashboard. The table is built with SLDS markup (rather than `lightning-datatable`) to render color-coded status badges, driven by the live formula field.

## Engineering decisions worth noting

**Calculate vs. act — formula field plus batch.** SLA status is shown in real time by a formula field (always accurate on read, zero cost, no job lag) but acted upon by a batch. Formula fields are passive — they compute but cannot trigger automation. The batch handles the active side: detecting risk and escalating. Each tool does what it is good at, and the dashboard reflects real-time risk while escalation remains reliable and reactive.

**Batch enqueues Queueable.** The batch is good at scanning many records; the Queueable is good at executing a decoupled unit of work. Splitting them keeps responsibilities clean and leaves room for the escalation step to make external callouts later.

**Custom Metadata injected for deterministic tests.** Reading the org's real metadata records during tests is fragile — a config change could break unrelated tests. The service exposes its config cache through a `@TestVisible` property setter, so tests inject controlled configuration and stay isolated, while production behavior is unchanged.

**Timezone-safe SLA math.** SLA windows are computed from epoch milliseconds (`DateTime.getTime()`) rather than direct DateTime subtraction, avoiding precision and timezone ambiguity.

## Testing

`CaseSlaManagerTest` covers all classes with deterministic, injected configuration:

- Prioritization — Platinum critical (full score), Standard fallback, bulk (200 cases)
- SLA batch — breach detection and automatic escalation
- Queueable — escalation tested directly via `System.enqueueJob` inside `Test.startTest/stopTest`
- Controller — risk-ordered query returns the expected wrapper data

All project classes are above the Salesforce 75% minimum (controller 100%, queueable 93%, service 87%, batch 80%).

## Tech stack

- Apex (Batchable, Queueable, Schedulable, TriggerHandler pattern)
- Custom Metadata Types (externalized business configuration)
- Lightning Web Components (`@wire`, SLDS table, formula-driven styling)
- SOQL (selective queries, risk-based ordering)
- Salesforce DX / source-driven development

## Setup

```bash
sf org login web --alias sla-dev --set-default
sf project deploy start --source-dir force-app
sf apex run test --class-names CaseSlaManagerTest --result-format human --code-coverage --synchronous
```

Add the `caseSlaDashboard` component to a Lightning page via the App Builder.

To schedule the SLA evaluation batch (e.g. every hour):

```apex
System.schedule('Hourly SLA Evaluation', '0 0 * * * ?', new SlaEvaluationScheduler());
```

## Notes

Account tier is derived from the standard `Account.Rating` field (Hot → Platinum, Warm → Gold, Cold → Silver) as a deliberate simplification to avoid an extra custom field. In a production system this would typically be a dedicated tier field.