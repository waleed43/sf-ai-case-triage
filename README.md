# AI Case Triage for Salesforce

> **Portfolio project.** This is a demo build by Waleed Rafique. It is not client work and makes no claims about real-world results.

When a Case is created, an LLM reads it in the background and fills in a **summary, priority, category and sentiment**. Agents see the result in a Lightning Web Component on the Case page and can re-run it with one click. If the AI is down or returns something unusable, **keyword and origin rules still set a priority**, so no Case is left untriaged.

## Demo video

[![Demo of sf-ai-case-triage](docs/demo/demo.gif)](docs/demo/demo.mp4)

Click the preview to open the full 56 s walkthrough with English voiceover ([`docs/demo/demo.mp4`](docs/demo/demo.mp4); [transcript](docs/demo/narration.md)), recorded in a Salesforce Developer Edition org with clearly fake "Demo" data. It opens a Demo Case, runs **Re-run AI triage**, and shows the result from a real LLM call (a Google Gemini model through its OpenAI-compatible endpoint): summary, priority, category and sentiment, with the source shown as AI. Two more Cases show different results. The video recording used a temporary key that was removed from the org afterwards, so the demo org itself is back to the rules fallback.

## The problem

Support agents read every new Case before they can sort it. Urgent problems ("our site is down") wait in the same queue as simple questions, and priority depends on whoever happens to pick the Case up.

## Features

- **Async LLM callout.** A `Queueable` that implements `Database.AllowsCallouts` does the work, so saving a Case never waits on the AI. The trigger only enqueues the job.
- **No key in code.** The endpoint is the `LLM_API` **Named Credential**. The API key lives on the `LLM_API` **External Credential** principal and is injected as the `Authorization` header by the platform. Apex only calls `callout:LLM_API` plus a configurable path.
- **Rule-based fallback** when the LLM is disabled, the callout throws or times out, the API returns a non-2xx status, or the model returns invalid JSON or an unknown priority.
- **Strict response validation.** JSON mode, temperature 0, and the priority and sentiment are checked against the picklist values before anything is written.
- **Bulk-safe.** Up to 50 Cases per job (callout limit is 100). The remaining Cases are chained into a new job. All callouts happen before a single DML.
- **LWC panel** (`caseTriagePanel`): summary, colour-coded priority, category, sentiment, source (AI or Rules), last run time, a re-run button and auto-refresh while the job runs.
- **Any OpenAI-compatible provider.** The base URL is on the Named Credential, and the chat path (`Chat_Path__c`) and model (`Model__c`) are on the `AI Triage Settings` custom setting. Defaults are OpenAI's. See [Using another provider](#using-another-openai-compatible-provider-eg-gemini).
- **Kill switch.** Tick `Disabled__c` on the `AI Triage Settings` custom setting to use rules only.
- **Tests.** Apex tests with an `HttpCalloutMock` cover the success path and every fallback path. Jest tests cover the LWC.

## Architecture

```mermaid
flowchart LR
    A[Case insert] --> B[CaseTriageTrigger<br/>before: status = Queued<br/>after: enqueue]
    B --> C[CaseTriageQueueable<br/>Database.AllowsCallouts]
    C --> D[CaseTriageService]
    D -->|AI enabled| E[LlmTriageClient<br/>callout:LLM_API]
    E --> F[(Named Credential LLM_API<br/>+ External Credential<br/>Authorization header)]
    F --> G[LLM API<br/>OpenAI-compatible]
    E -->|HTTP error / timeout /<br/>invalid JSON| H[RuleBasedTriage<br/>keywords + Origin]
    D -->|AI disabled| H
    D --> I[Update Case<br/>Priority, AI_* fields]
    I --> J[caseTriagePanel LWC<br/>on Case record page]
    J -->|Re-run| K[CaseTriageController.rerunTriage]
    K --> C
```

### 1. Async callout in a Queueable

`CaseTriageTrigger` (before and after insert) → `CaseTriageTriggerHandler` marks new Cases `Queued` and calls `CaseTriageQueueable.enqueue(ids)`. The Queueable implements `Queueable, Database.AllowsCallouts`. It loads the Cases, makes all callouts, then performs one `Database.update(..., false)`. It checks the queueable limit before enqueuing, so bulk loads and batch contexts don't throw.

### 2. Named Credential and External Credential

| Metadata                        | What it holds                                                                                                                                         |
| ------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| `externalCredentials/LLM_API`   | Custom auth protocol, a Named Principal `LLM_Principal`, and an auth header `Authorization: Bearer {!$Credential.LLM_API.ApiKey}`                     |
| `namedCredentials/LLM_API`      | Base URL `https://api.openai.com` (change it for any OpenAI-compatible provider), linked to the External Credential, with formulas allowed in headers |
| `permissionsets/AI_Case_Triage` | External Credential principal access, Apex class access and field permissions                                                                         |

The `ApiKey` value is typed into Setup after deploy. It is **never** in this repo. The test `insertRunsAsyncLlmTriage` asserts that Apex does not set an `Authorization` header.

### 3. Rule-based fallback

`RuleBasedTriage` runs whenever the LLM path can't give a valid answer:

| Rule                                                                                                                          | Result                               |
| ----------------------------------------------------------------------------------------------------------------------------- | ------------------------------------ |
| Subject or description contains `urgent`, `down`, `outage`, `critical`, `emergency` or `asap` (whole words, case-insensitive) | **High**                             |
| Otherwise contains `error`, `failed`, `failing`, `broken`, `bug`, `slow`, `unable` or `cannot`                                | **Medium**                           |
| Otherwise                                                                                                                     | **Low**                              |
| `Origin` is `Phone` (or `Chat`)                                                                                               | Bump one level (Low → Medium → High) |

The Case gets `AI_Triage_Status__c = Rules`, category `Unclassified`, and `AI_Triage_Error__c` stores the reason (for example `LLM returned HTTP 500` or `Invalid JSON from LLM: ...`). The LWC shows a warning banner for these Cases. Word boundaries mean "download" or "shutdown" do not count as "down".

Tests for this path are in `CaseTriageTest` (invalid JSON, unknown priority, HTTP 500, callout exception, AI disabled) and `RuleBasedTriageTest` (each keyword group, word boundaries, Phone bump, default Low).

## Project structure

```
force-app/main/default
├── classes
│   ├── CaseTriageTriggerHandler.cls   # marks Queued, enqueues job
│   ├── CaseTriageQueueable.cls        # Queueable + Database.AllowsCallouts, chaining
│   ├── CaseTriageService.cls          # LLM first, rules on any failure
│   ├── LlmTriageClient.cls            # callout:LLM_API, payload + strict JSON parsing
│   ├── RuleBasedTriage.cls            # keyword + Origin fallback
│   ├── AiTriageConfig.cls             # model name + kill switch (custom setting)
│   ├── CaseTriageController.cls       # LWC: getTriage (cacheable), rerunTriage
│   ├── TriageResult.cls
│   └── *Test.cls, LlmCalloutMock.cls  # Apex tests + HttpCalloutMock
├── triggers/CaseTriageTrigger.trigger
├── lwc/caseTriagePanel                # record page panel + Jest tests
├── objects/Case/fields                # AI_Summary__c, AI_Category__c, AI_Sentiment__c, AI_Triage_Status__c, ...
├── objects/AI_Triage_Settings__c      # hierarchy custom setting (non-secret)
├── externalCredentials/LLM_API
├── namedCredentials/LLM_API
└── permissionsets/AI_Case_Triage
```

## Setup and deploy

Prerequisites: [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) (`sf`), Node 20+, and a Dev Hub (for scratch orgs) or a free [Developer Edition org](https://developer.salesforce.com/signup).

```bash
git clone https://github.com/waleed43/sf-ai-case-triage.git
cd sf-ai-case-triage
npm install

# Option A: scratch org
sf org login web --set-default-dev-hub --alias devhub
sf org create scratch --definition-file config/project-scratch-def.json --alias triage --set-default --duration-days 7
sf project deploy start
# Option B: Developer Edition org
sf org login web --alias triage --set-default
sf project deploy start

sf org assign permset --name AI_Case_Triage
sf apex run test --test-level RunLocalTests --code-coverage --result-format human --wait 10
```

After deploy:

1. **Add the key.** In Setup, go to **Named Credentials → External Credentials → LLM API → Principals → LLM_Principal**. Add an authentication parameter named `ApiKey` with your LLM API key. Use a placeholder such as `sk-REPLACE_ME` if you only want to see the fallback.
2. **Assign the permission set.** `AI_Case_Triage` must be assigned to every user who creates Cases, including integration users, because the job runs as that user.
3. **The panel is already on the page.** The deploy includes the `Case_AI_Triage_Record_Page` FlexiPage and sets it as the org default Case record page, using an action override on `Case.object-meta.xml`. Remove that override if your org has its own Case page, and add the **AI Case Triage Panel** in Lightning App Builder instead.
4. **Optional.** In Setup, go to **Custom Settings → AI Triage Settings** to set `Model__c` (default `gpt-4o-mini`), `Chat_Path__c` (default `/v1/chat/completions`) or tick `Disabled__c`.

Optional demo data: `sf apex run --file scripts/apex/demo-data.apex` creates a few clearly fake "Demo" Accounts and Cases.

To try it, create a Case with the subject "Our site is down". With a valid key you get an AI summary. With no key or a bad key, the rules set **High** and the panel shows the fallback banner.

### Using another OpenAI-compatible provider (e.g. Gemini)

The client sends a standard chat-completions request (JSON mode, temperature 0) with `Authorization: Bearer <key>`, so any compatible provider works. Change three things, none of them in code:

| Setting                                                              | OpenAI (default)         | Google Gemini                                          |
| -------------------------------------------------------------------- | ------------------------ | ------------------------------------------------------ |
| Named Credential `LLM API` → URL                                     | `https://api.openai.com` | `https://generativelanguage.googleapis.com`            |
| Custom setting `AI Triage Settings` → `Chat_Path__c`                 | `/v1/chat/completions`   | `/v1beta/openai/chat/completions`                      |
| Custom setting `AI Triage Settings` → `Model__c`                     | `gpt-4o-mini`            | a model your key can use, e.g. `gemini-3.1-flash-lite` |
| External Credential `LLM API` → principal `LLM_Principal` → `ApiKey` | your OpenAI key          | your Gemini API key                                    |

List the models your key can use with the provider's `/models` endpoint (for Gemini: `GET /v1beta/openai/models`). Some providers wrap the JSON in a markdown code fence even in JSON mode, so the parser strips a surrounding fence before validating. Keep the repo defaults as they are if you only deploy to try it out, and set the values per org in Setup.

## Local checks (no org needed)

```bash
npm run lint              # ESLint for LWC
npm run test:unit         # Jest tests for the LWC
npm run prettier:verify   # Prettier (also parses every Apex class/trigger)
npm run validate:xml      # all metadata XML well-formed
```

A GitHub Actions workflow that runs the same checks is included at `ci/github-actions-ci.yml`. To enable it, move the file to `.github/workflows/`.

## Skills demonstrated

- Apex async patterns: Queueable with `Database.AllowsCallouts`, chaining, and limit-aware enqueueing
- Secure integrations: Named Credential plus External Credential (Custom auth header), and permission-set principal access
- LLM integration: prompt design, JSON mode, response validation and graceful degradation
- Trigger design: thin trigger and handler, bulk-safe, and callouts kept out of the trigger
- `HttpCalloutMock` testing of success and failure paths, and the `Assert` class
- Lightning Web Components: `@wire` with a cacheable Apex method, imperative Apex, `refreshApex`, toasts, polling and the `lwc:if` directive
- Jest testing for LWC, ESLint, Prettier, and GitHub Actions CI

## Tested in a Developer Edition org

Deployed with `sf project deploy start` to a free Salesforce Developer Edition org (first on 2 Dec 2026, re-run on 4 Dec 2026 after adding the configurable chat path). The Apex tests were run there with `sf apex run test --code-coverage`:

| Tests | Result      | Coverage of this project's classes and triggers |
| ----- | ----------- | ----------------------------------------------- |
| 24    | all passing | **98.4%** (180/183 lines)                       |

![Apex test results](docs/screenshots/apex-test-results.png)

## Screenshots

These are from the demo org, with clearly fake "Demo" Cases, taken while a real LLM key (Google Gemini via its OpenAI-compatible endpoint) was configured. The panel shows the AI summary, priority, category, sentiment and the source (AI). The key was removed from the org after recording. Without a key, or if the call fails, the same panel shows the rules fallback banner instead.

**"Checkout page is down" from Phone → High / Outage / Negative**

![AI Triage panel on a Case record page](docs/screenshots/case-triage-panel.png)

**"Export to CSV failed" from Email → Medium / Bug / Neutral**

![AI Triage panel, medium priority](docs/screenshots/case-triage-medium.png)

## Licence

[MIT](LICENSE)
