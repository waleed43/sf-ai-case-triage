/**
 * Calls an OpenAI-compatible chat completions API through the LLM_API Named Credential.
 * The Authorization header is injected by the LLM_API External Credential, so no key
 * ever appears in Apex, metadata or debug logs.
 */
public with sharing class LlmTriageClient {
    public class LlmException extends Exception {
    }

    @TestVisible
    private static final String CREDENTIAL = 'callout:LLM_API';
    private static final Integer MAX_DESCRIPTION = 6000;
    private static final Set<String> PRIORITIES = new Set<String>{ 'High', 'Medium', 'Low' };
    private static final Set<String> SENTIMENTS = new Set<String>{ 'Positive', 'Neutral', 'Negative' };

    @TestVisible
    private static final String SYSTEM_PROMPT =
        'You are a support triage assistant. Read the support case and reply with JSON only, ' +
        'using exactly these keys: "summary" (max 60 words), "priority" (High, Medium or Low), ' +
        '"category" (one or two words, e.g. Billing, Login, Bug, Feature Request, Outage), ' +
        '"sentiment" (Positive, Neutral or Negative). Do not add any other text.';

    public TriageResult triage(Case c) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(CREDENTIAL + AiTriageConfig.chatPath());
        req.setMethod('POST');
        req.setTimeout(30000);
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(buildPayload(c)));

        HttpResponse res;
        try {
            res = new Http().send(req);
        } catch (CalloutException e) {
            throw new LlmException('Callout failed: ' + e.getMessage());
        }
        if (res.getStatusCode() < 200 || res.getStatusCode() > 299) {
            throw new LlmException('LLM returned HTTP ' + res.getStatusCode());
        }
        return parse(res.getBody());
    }

    @TestVisible
    private static Map<String, Object> buildPayload(Case c) {
        String text =
            'Subject: ' +
            blankIfNull(c.Subject) +
            '\nOrigin: ' +
            (String.isBlank(c.Origin) ? 'Unknown' : c.Origin) +
            '\nDescription: ' +
            blankIfNull(c.Description).abbreviate(MAX_DESCRIPTION);
        return new Map<String, Object>{
            'model' => AiTriageConfig.model(),
            'temperature' => 0,
            'response_format' => new Map<String, Object>{ 'type' => 'json_object' },
            'messages' => new List<Object>{
                new Map<String, Object>{ 'role' => 'system', 'content' => SYSTEM_PROMPT },
                new Map<String, Object>{ 'role' => 'user', 'content' => text }
            }
        };
    }

    /**
     * Parses the chat completion and validates the JSON the model returned.
     * Anything unexpected (bad JSON, missing keys, unknown priority) raises LlmException
     * so the caller can fall back to rules.
     */
    @TestVisible
    private static TriageResult parse(String body) {
        Map<String, Object> data;
        try {
            Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(body);
            List<Object> choices = (List<Object>) root.get('choices');
            Map<String, Object> message = (Map<String, Object>) ((Map<String, Object>) choices[0]).get('message');
            data = (Map<String, Object>) JSON.deserializeUntyped(stripCodeFence((String) message.get('content')));
        } catch (Exception e) {
            throw new LlmException('Invalid JSON from LLM: ' + e.getMessage());
        }
        if (data == null) {
            throw new LlmException('Invalid JSON from LLM: empty content');
        }

        TriageResult r = new TriageResult();
        r.summary = asString(data.get('summary'));
        r.priority = normalise(asString(data.get('priority')));
        r.category = asString(data.get('category'));
        r.sentiment = normalise(asString(data.get('sentiment')));
        r.source = TriageResult.SOURCE_AI;

        if (String.isBlank(r.summary) || !PRIORITIES.contains(r.priority)) {
            throw new LlmException('LLM JSON missing summary or has invalid priority: ' + r.priority);
        }
        if (!SENTIMENTS.contains(r.sentiment)) {
            r.sentiment = null;
        }
        r.summary = r.summary.abbreviate(32000);
        r.category = String.isBlank(r.category) ? 'General' : r.category.abbreviate(80);
        return r;
    }

    /** Some providers wrap JSON in a markdown code fence even in JSON mode. Remove it before parsing. */
    @TestVisible
    private static String stripCodeFence(String content) {
        String s = content == null ? '' : content.trim();
        if (s.startsWith('```')) {
            s = s.replaceFirst('^```[a-zA-Z]*\\s*', '').replaceFirst('\\s*```$', '');
        }
        return s.trim();
    }

    private static String asString(Object o) {
        return o == null ? null : String.valueOf(o).trim();
    }

    private static String normalise(String s) {
        return String.isBlank(s) ? null : s.toLowerCase().capitalize();
    }

    private static String blankIfNull(String s) {
        return s == null ? '' : s;
    }
}
