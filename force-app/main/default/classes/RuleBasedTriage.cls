/**
 * Deterministic fallback used when the LLM is disabled, the callout fails,
 * or the model returns invalid JSON. It always produces a priority so no Case is left untriaged.
 *
 * Rules:
 *  1. High keywords (urgent, down, outage, critical, emergency, asap) -> High
 *  2. Medium keywords (error, failed, broken, bug, slow, unable, cannot) -> Medium
 *  3. Otherwise -> Low
 *  4. Origin Phone (or Chat) bumps the priority one level, because those customers are usually blocked right now.
 */
public with sharing class RuleBasedTriage {
    private static final List<String> LEVELS = new List<String>{ 'Low', 'Medium', 'High' };
    private static final Pattern HIGH_WORDS = Pattern.compile('(?i)\\b(urgent|down|outage|critical|emergency|asap)\\b');
    private static final Pattern MEDIUM_WORDS = Pattern.compile(
        '(?i)\\b(error|failed|failing|broken|bug|slow|unable|cannot)\\b'
    );
    @TestVisible
    private static final Set<String> ESCALATING_ORIGINS = new Set<String>{ 'Phone', 'Chat' };

    public static TriageResult triage(Case c, String reason) {
        String text = (c.Subject == null ? '' : c.Subject) + ' ' + (c.Description == null ? '' : c.Description);

        Integer level = 0;
        if (HIGH_WORDS.matcher(text).find()) {
            level = 2;
        } else if (MEDIUM_WORDS.matcher(text).find()) {
            level = 1;
        }
        if (c.Origin != null && ESCALATING_ORIGINS.contains(c.Origin)) {
            level = Math.min(level + 1, 2);
        }

        TriageResult r = new TriageResult();
        r.priority = LEVELS[level];
        r.category = 'Unclassified';
        r.sentiment = null;
        r.summary = 'AI summary unavailable. Priority was set by keyword and origin rules.';
        r.source = TriageResult.SOURCE_RULES;
        r.error = reason;
        return r;
    }
}
