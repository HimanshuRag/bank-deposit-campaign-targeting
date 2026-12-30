# Business requirements, user stories and UAT

Status: proposed design for a portfolio case study. The operating process, service levels and approval rules below are proposed, not observations from the source bank.

## Business requirements

**Objective:** give the campaign team a consistent way to order outbound calls, limit repeated contacts, and measure campaign performance.

**Scope:** term-deposit telephone campaigns, pre-call prioritisation, contact logging, exception approval and monthly reporting.

**Out of scope:** credit decisions, deposit pricing, automated sales calls and changes to core banking products.

| Stakeholder | Interest |
|---|---|
| Campaign Manager | Campaign objectives, segmentation and capacity |
| Contact Centre Agent | Clear daily queue and simple outcome logging |
| Contact Centre Supervisor | Exceptions and agent workload |
| Marketing Analytics | KPI consistency and experiment evaluation |
| Compliance | Consent, suppression, fairness and audit |
| IT / CRM Administrator | Data integration and workflow support |

| ID | Requirement | Priority |
|---|---|---|
| BR01 | Load campaign data, reconcile record counts and stop on critical data-quality failures. | Must |
| BR02 | Assign one priority tier using previous outcome and job, in the documented order. | Must |
| BR03 | Exclude duration, current contact count and current outcome from pre-call prioritisation. | Must |
| BR04 | Check consent and do-not-contact status before the first call and before every follow-up. | Must |
| BR05 | After three contacts without a subscription, require supervisor approval before another contact. | Must |
| BR06 | Stop further calls immediately when the client subscribes, declines further contact or opts out. | Must |
| BR07 | Log each routing decision, contact, approval and rule version. | Must |
| BR08 | Provide monthly KPIs by period, tier and channel, with counts and rates. | Must |
| BR09 | Support randomized pilot assignment at client level and retain the assignment. | Should |
| BR10 | Allow a Campaign Manager to pause the automated workflow and return to manual routing. | Must |

**Non-functional requirements:** restrict client data to authorised campaign staff; set retention according to the bank's policy; make daily queue generation idempotent so reruns do not create duplicate tasks; generate the daily queue before the contact centre opens.

**Risks:** segment performance may drift; occupation-based prioritisation may raise fairness concerns; limiting contacts may lose subscriptions; missing consent data could cause an improper call. Mitigations are monthly monitoring, compliance review, a randomized pilot and a fail-closed consent check.

## User stories and acceptance criteria

| ID | User story | Acceptance criteria | Requirements |
|---|---|---|---|
| US01 | As a Campaign Manager, I want clients ordered before a campaign starts so that limited calling capacity is used first where response is most likely. | Previous success maps to tier 1 even if the client is a student or retired. Each eligible client receives exactly one tier. | BR02, BR03 |
| US02 | As an Agent, I want suppressed clients removed from my queue so that I do not make an unauthorised call. | No call task is created when consent is missing, withdrawn or recorded as do-not-contact. | BR04, BR06 |
| US03 | As a Supervisor, I want to review further contacts after the third attempt so that repeated calling is controlled. | After three contacts, the workflow creates one approval request. Rejection or expiry closes the campaign contact; approval permits one additional contact. | BR05 |
| US04 | As an Agent, I want a recorded subscription or opt-out to close the task so that the client is not called again. | No further task is scheduled after either outcome. | BR06, BR07 |
| US05 | As a Marketing Analyst, I want reconciled monthly KPIs so that campaign reviews use consistent numbers. | Dashboard totals equal the loaded fact table; rates are calculated from summed counts. | BR01, BR08 |
| US06 | As a Marketing Analyst, I want stable random assignment so that the pilot can be evaluated fairly. | Each client is assigned once, and all that client's tasks keep the same arm. | BR09 |
| US07 | As a Campaign Manager, I want to pause automation so that the team can continue safely during an incident. | Pausing stops new automated tasks and routes pending work to a manual queue with an audit entry. | BR07, BR10 |

## UAT cases

Cases marked **Data** use the historical public dataset. Cases marked **Test fixture** describe proposed runtime tests; any fixture values are test inputs only and are not part of the analytical dataset. Runtime workflow cases are specified here and would be executed when the workflow is implemented.

| ID | Story | Type | Test | Expected result |
|---|---|---|---|---|
| UAT01 | US05 | Data | Run the download and pipeline on the UCI file. | Checksum passes; 41,188 records, 4,640 subscriptions and 105,754 contacts are loaded. |
| UAT02 | US01 | Data | Compare tier assignment with previous outcome and job for every record. | Every record follows its documented tier; development-period yields decrease from tier 1 to tier 4. |
| UAT03 | US01 | Data | Inspect the proposed contact queue. | Queue is ordered by tier and contains no current outcome, duration or current contact-count fields. |
| UAT04 | US01 | Test fixture | Run staging with an invalid subscription outcome. | Critical data-quality check stops the pipeline. |
| UAT05 | US02 | Test fixture | Submit a client with missing consent and another marked do-not-contact. | Both are suppressed; neither receives a call task. |
| UAT06 | US03 | Test fixture | Record a third unsuccessful contact. | One supervisor approval request is created; no fourth call is scheduled before approval. |
| UAT07 | US03 | Test fixture | Leave an approval request unanswered for one business day. | Reminder is sent; after a second business day the request expires and the case closes. |
| UAT08 | US04 | Test fixture | Record subscription, then separately record an opt-out for another client. | Both cases close and any pending follow-up is cancelled. |
| UAT09 | US05 | Data | Sum the Power BI fact table and join it to both dimensions. | Row count remains 41,188; subscriptions and contacts match UAT01. |
| UAT10 | US06 | Test fixture | Rerun daily queue generation for the same client and campaign. | No duplicate task is created and pilot assignment is unchanged. |
| UAT11 | US07 | Test fixture | Pause the workflow while tasks are pending. | Pending tasks move to manual routing; the pause and actor are logged. |
| UAT12 | US03 | Test fixture | Approve an exception, then record the additional approved contact without a subscription. | Any further contact requires a new approval. |

**Proposed exit criteria:** all Must-requirement tests pass, no open critical or high-severity defects, and sign-off by the Campaign Manager and Compliance.
