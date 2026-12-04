# Narration: AI Case Triage demo video

English voiceover for [`demo.mp4`](demo.mp4). Generated with ElevenLabs text-to-speech (voice "JeongHun - Calm, Professional, Clear", model eleven_v4). The text below is the script. Times are approximate.

| Time | Narration                                                                                                                                 |
| ---- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| 0:00 | This is AI Case Triage, built with Apex, Lightning Web Components and an LLM.                                                             |
| 0:07 | A background Queueable job calls the model through a Named Credential, so the API key never appears in code. Let's re-run the triage.     |
| 0:16 | The panel shows progress while the job runs, then refreshes by itself. Saving a case never waits for the AI.                              |
| 0:24 | The result comes from a real LLM, Google Gemini: a summary, priority High, category Outage, and negative sentiment.                       |
| 0:35 | Other cases get their own results. A CSV export error is Medium and a Bug, and a plain how-to question is Low, Billing.                   |
| 0:46 | And if the LLM fails or returns bad JSON, simple keyword rules still set a priority, so no case is left untriaged. The code is on GitHub. |

The video uses clearly fake "Demo" data and no real credentials.
