trigger CaseTriageTrigger on Case(before insert, after insert) {
    if (Trigger.isBefore) {
        CaseTriageTriggerHandler.beforeInsert(Trigger.new);
    } else {
        CaseTriageTriggerHandler.afterInsert(Trigger.new);
    }
}
