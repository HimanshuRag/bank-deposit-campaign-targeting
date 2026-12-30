# Campaign contact process and Power Automate specification

The current-state map below is an assumed baseline for this case study. The public dataset does not record the bank's internal workflow. The future state is a proposal and has not been deployed.

## As-is (assumed)

```mermaid
flowchart LR
    subgraph M[Campaign Manager]
      A([Start campaign]) --> B[Export client list]
      B --> C[Distribute lists to agents]
    end
    subgraph AG[Contact Centre Agent]
      C --> D[Call client]
      D --> E[Record outcome]
      E --> F{Subscribed?}
      F -- No --> G[Agent decides whether to call again]
      G --> D
      F -- Yes --> H[Close case]
    end
    H --> I([End])
```

Assumed pain points to validate with stakeholders: inconsistent prioritisation, no standard stopping point, and manual assembly of campaign reports.

## To-be process map

The pools below represent BPMN participants and lanes. An editable BPMN 2.0 model is available in [to_be_campaign.bpmn](to_be_campaign.bpmn).

```mermaid
flowchart TD
    A([Start: daily campaign schedule]) --> B[Load and validate campaign list]
    B --> C{Data valid?}
    C -- No --> D[Notify Campaign Manager and stop load]
    D --> X([End: load stopped])
    C -- Yes --> E{Consent recorded and not suppressed?}
    E -- No --> F[Suppress client and log reason]
    F --> Y([End: suppressed])
    E -- Yes --> G[Assign tier and retain pilot arm]
    G --> H[Create call task]
    H --> I[Agent calls and records outcome]
    I --> J{Subscription, refusal or opt-out?}
    J -- Yes --> K[Close case and cancel follow-ups]
    K --> Z([End: closed])
    J -- No --> L{Control arm?}
    L -- Yes --> M[Continue existing contact process]
    M --> Z2([End: control handoff])
    L -- No --> N{Three or more contacts?}
    N -- No --> H
    N -- Yes --> O[Request supervisor approval]
    O --> P{Approved?}
    P -- Yes --> Q[Grant one additional contact]
    Q --> R[Recheck consent before next call]
    R --> S[Agent makes one approved call]
    S --> T[Log outcome and update case]
    T --> U([End: workflow cycle])
    P -- No or expired --> K
```

For readability, the diagram shows one workflow cycle. In the implementation, each approved additional call returns through the outcome decision: a subscription, refusal or opt-out closes the case; otherwise another supervisor approval is required before any further call. Every scheduled call rechecks consent immediately before dialling.

## Proposed Power Automate design

| Step | Component | Behaviour |
|---|---|---|
| 1 | Recurrence trigger | Run each business morning before the contact centre opens. |
| 2 | CRM / Dataverse query | Retrieve eligible campaign items that do not already have a task for the same campaign. |
| 3 | Condition | Stop and notify the Campaign Manager if the load fails validation. Never create tasks when consent is unknown. |
| 4 | Dataverse | Store tier, rule version, pilot arm and a unique key of campaign ID plus client ID. |
| 5 | Create task | Create one call task, ordered by tier. |
| 6 | Record-updated trigger | When the agent records an outcome, close the case for subscription, refusal or opt-out; update suppression immediately for an opt-out. |
| 7 | Condition | For a treatment client without a closing outcome, schedule another call if fewer than three contacts have occurred. Control clients follow the existing process. |
| 8 | Approvals | At three or more contacts, start a supervisor approval. Send a reminder after one business day. Expire after two business days without sending another call. |
| 9 | Approval result | Approval authorises exactly one additional contact, after another consent check. Rejection closes the case. |
| 10 | Error handling | Use a failure scope to write an error log, notify the CRM Administrator and place unresolved work in a manual queue. |
| 11 | Weekly digest | Send Campaign Manager the subscription, workload, approval and opt-out KPIs. |

Use trigger concurrency or a transaction on the unique key to prevent duplicate tasks. Keep personal client information inside the bank's approved CRM; do not include it in exported analytical files. Document connector licensing and permissions during solution design.

## Go-live and monitoring

1. Run the future-state routing in shadow mode and compare generated tiers with UAT results.
2. Launch a randomized pilot after Compliance sign-off.
3. Review weekly guardrails: unauthorised contacts, opt-outs, complaints and subscription rates.
4. Pause automation immediately if unauthorised contacts occur. Roll back to manual routing through the Campaign Manager.
