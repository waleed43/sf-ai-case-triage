/**
 * Before insert: mark new Cases as Queued.
 * After insert: hand the Ids to the async Queueable (no callouts in the trigger itself).
 */
public with sharing class CaseTriageTriggerHandler {
    public static void beforeInsert(List<Case> newCases) {
        for (Case c : newCases) {
            if (c.AI_Triage_Status__c == null) {
                c.AI_Triage_Status__c = 'Queued';
            }
        }
    }

    public static void afterInsert(List<Case> newCases) {
        List<Id> ids = new List<Id>();
        for (Case c : newCases) {
            if (c.AI_Triage_Status__c == 'Queued') {
                ids.add(c.Id);
            }
        }
        CaseTriageQueueable.enqueue(ids);
    }
}
