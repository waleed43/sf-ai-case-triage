/**
 * Runs the LLM callouts asynchronously so saving a Case is never slowed down by the AI.
 * Processes up to MAX_CASES_PER_JOB cases and chains a new job for the rest.
 */
public with sharing class CaseTriageQueueable implements Queueable, Database.AllowsCallouts {
    private final List<Id> caseIds;

    public CaseTriageQueueable(List<Id> caseIds) {
        this.caseIds = caseIds;
    }

    public void execute(QueueableContext ctx) {
        Set<Id> current = new Set<Id>();
        List<Id> remaining = new List<Id>();
        for (Id caseId : caseIds) {
            if (current.size() < CaseTriageService.MAX_CASES_PER_JOB) {
                current.add(caseId);
            } else {
                remaining.add(caseId);
            }
        }

        // 1. all callouts first ...
        List<Case> updates = CaseTriageService.triage(CaseTriageService.loadCases(current));
        // 2. ... then one DML statement
        if (!updates.isEmpty()) {
            for (Database.SaveResult sr : Database.update(updates, false)) {
                if (!sr.isSuccess()) {
                    System.debug(LoggingLevel.ERROR, 'AI triage update failed: ' + sr.getErrors());
                }
            }
        }
        // Queueables cannot be chained inside Apex tests
        if (!remaining.isEmpty() && !Test.isRunningTest()) {
            System.enqueueJob(new CaseTriageQueueable(remaining));
        }
    }

    /** Enqueues a job if the transaction still has room for one; returns the job Id or null. */
    public static Id enqueue(List<Id> caseIds) {
        if (caseIds == null || caseIds.isEmpty()) {
            return null;
        }
        if (Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) {
            System.debug(LoggingLevel.WARN, 'Queueable limit reached; cases stay Queued: ' + caseIds);
            return null;
        }
        return System.enqueueJob(new CaseTriageQueueable(caseIds));
    }
}
