/**
 * Orchestrates triage for a list of Cases: LLM first, rules as a fallback.
 * Callouts happen first and DML is left to the caller, so no "uncommitted work pending" errors.
 */
public with sharing class CaseTriageService {
    /** Callout limit is 100 per transaction; stay well below it and chain the rest. */
    public static final Integer MAX_CASES_PER_JOB = 50;

    @TestVisible
    private static LlmTriageClient client = new LlmTriageClient();

    public static List<Case> loadCases(Set<Id> caseIds) {
        return [
            SELECT Id, Subject, Description, Origin, Priority
            FROM Case
            WHERE Id IN :caseIds
        ];
    }

    public static List<Case> triage(List<Case> cases) {
        Boolean aiEnabled = AiTriageConfig.isAiEnabled();
        List<Case> updates = new List<Case>();
        for (Case c : cases) {
            TriageResult r;
            if (!aiEnabled) {
                r = RuleBasedTriage.triage(c, 'AI disabled in AI Triage Settings');
            } else {
                try {
                    r = client.triage(c);
                } catch (Exception e) {
                    // Any failure (HTTP error, timeout, invalid JSON) -> deterministic rules
                    r = RuleBasedTriage.triage(c, e.getMessage());
                }
            }
            updates.add(toCase(c.Id, r));
        }
        return updates;
    }

    @TestVisible
    private static Case toCase(Id caseId, TriageResult r) {
        return new Case(
            Id = caseId,
            Priority = r.priority,
            AI_Summary__c = r.summary,
            AI_Category__c = r.category,
            AI_Sentiment__c = r.sentiment,
            AI_Triage_Status__c = r.source,
            AI_Triage_Error__c = r.error == null ? null : r.error.abbreviate(255),
            AI_Last_Triaged__c = System.now()
        );
    }
}
