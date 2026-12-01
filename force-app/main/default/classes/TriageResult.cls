/**
 * Value object returned by both the LLM client and the rule-based fallback.
 */
public with sharing class TriageResult {
    public static final String SOURCE_AI = 'AI';
    public static final String SOURCE_RULES = 'Rules';

    public String summary;
    public String priority;
    public String category;
    public String sentiment;
    /** AI or Rules */
    public String source;
    /** Why the fallback was used (null when the LLM succeeded). */
    public String error;
}
