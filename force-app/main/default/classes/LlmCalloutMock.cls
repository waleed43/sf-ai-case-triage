/**
 * Configurable HttpCalloutMock for the LLM API. Never makes a real callout.
 */
@IsTest
public class LlmCalloutMock implements HttpCalloutMock {
    public Integer statusCode = 200;
    public String body;
    public Boolean throwError = false;
    public Integer calls = 0;
    public HttpRequest lastRequest;

    /** A valid chat completion whose message content is the given triage JSON. */
    public static LlmCalloutMock success(String priority, String category, String sentiment) {
        Map<String, Object> content = new Map<String, Object>{
            'summary' => 'Customer cannot log in after password reset.',
            'priority' => priority,
            'category' => category,
            'sentiment' => sentiment
        };
        return withContent(JSON.serialize(content));
    }

    public static LlmCalloutMock withContent(String content) {
        LlmCalloutMock m = new LlmCalloutMock();
        m.body = JSON.serialize(
            new Map<String, Object>{
                'choices' => new List<Object>{
                    new Map<String, Object>{
                        'message' => new Map<String, Object>{ 'role' => 'assistant', 'content' => content }
                    }
                }
            }
        );
        return m;
    }

    public static LlmCalloutMock httpError(Integer code) {
        LlmCalloutMock m = new LlmCalloutMock();
        m.statusCode = code;
        m.body = '{"error":{"message":"server error"}}';
        return m;
    }

    public HttpResponse respond(HttpRequest req) {
        calls++;
        lastRequest = req;
        if (throwError) {
            throw new CalloutException('Read timed out');
        }
        HttpResponse res = new HttpResponse();
        res.setStatusCode(statusCode);
        res.setHeader('Content-Type', 'application/json');
        res.setBody(body);
        return res;
    }
}
