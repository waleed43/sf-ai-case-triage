/**
 * Reads non-secret settings from the AI_Triage_Settings__c hierarchy custom setting.
 * The API key is NOT here: it is stored in the LLM_API External Credential.
 */
public with sharing class AiTriageConfig {
    public static final String DEFAULT_MODEL = 'gpt-4o-mini';

    @TestVisible
    private static AI_Triage_Settings__c settingsOverride;

    private static AI_Triage_Settings__c settings() {
        if (settingsOverride != null) {
            return settingsOverride;
        }
        AI_Triage_Settings__c s = AI_Triage_Settings__c.getInstance();
        return s == null ? new AI_Triage_Settings__c() : s;
    }

    public static String model() {
        String m = settings().Model__c;
        return String.isBlank(m) ? DEFAULT_MODEL : m;
    }

    public static Boolean isAiEnabled() {
        return settings().Disabled__c != true;
    }
}
