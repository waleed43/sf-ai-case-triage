/**
 * Backs the caseTriagePanel LWC on the Case record page.
 */
public with sharing class CaseTriageController {
    @AuraEnabled(cacheable=true)
    public static Case getTriage(Id caseId) {
        List<Case> rows = [
            SELECT
                Id,
                CaseNumber,
                Priority,
                AI_Summary__c,
                AI_Category__c,
                AI_Sentiment__c,
                AI_Triage_Status__c,
                AI_Triage_Error__c,
                AI_Last_Triaged__c
            FROM Case
            WHERE Id = :caseId
            WITH USER_MODE
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    /** Re-runs the triage asynchronously; returns the AsyncApexJob Id. */
    @AuraEnabled
    public static String rerunTriage(Id caseId) {
        try {
            Database.update(new Case(Id = caseId, AI_Triage_Status__c = 'Queued'), AccessLevel.USER_MODE);
            Id jobId = CaseTriageQueueable.enqueue(new List<Id>{ caseId });
            return jobId == null ? null : String.valueOf(jobId);
        } catch (Exception e) {
            AuraHandledException ex = new AuraHandledException(e.getMessage());
            ex.setMessage(e.getMessage());
            throw ex;
        }
    }
}
