@IsTest
private class LlmTriageClientTest {
    @IsTest
    static void payloadUsesConfiguredModelAndJsonMode() {
        AiTriageConfig.settingsOverride = new AI_Triage_Settings__c(Model__c = 'my-model');
        Map<String, Object> payload = LlmTriageClient.buildPayload(new Case(Subject = 'Hi', Description = 'Body'));
        Assert.areEqual('my-model', payload.get('model'));
        Assert.areEqual(0, payload.get('temperature'));
        Assert.areEqual('json_object', ((Map<String, Object>) payload.get('response_format')).get('type'));
        Assert.areEqual(2, ((List<Object>) payload.get('messages')).size());
    }

    @IsTest
    static void defaultModelWhenBlank() {
        AiTriageConfig.settingsOverride = new AI_Triage_Settings__c();
        Assert.areEqual(AiTriageConfig.DEFAULT_MODEL, AiTriageConfig.model());
        Assert.isTrue(AiTriageConfig.isAiEnabled());
    }

    @IsTest
    static void parseValidResponse() {
        String body = LlmCalloutMock.withContent(
                '{"summary":"Card declined","priority":"LOW","category":"","sentiment":"angry"}'
            )
            .body;
        TriageResult r = LlmTriageClient.parse(body);
        Assert.areEqual('Low', r.priority);
        Assert.areEqual('General', r.category, 'Blank category defaults to General');
        Assert.isNull(r.sentiment, 'Unknown sentiment is dropped instead of failing');
        Assert.areEqual('AI', r.source);
    }

    @IsTest
    static void parseRejectsMissingSummary() {
        String body = LlmCalloutMock.withContent('{"priority":"High"}').body;
        try {
            LlmTriageClient.parse(body);
            Assert.fail('Expected LlmException');
        } catch (LlmTriageClient.LlmException e) {
            Assert.isTrue(e.getMessage().contains('missing summary'));
        }
    }

    @IsTest
    static void parseRejectsNonChatBody() {
        try {
            LlmTriageClient.parse('<html>Bad gateway</html>');
            Assert.fail('Expected LlmException');
        } catch (LlmTriageClient.LlmException e) {
            Assert.isTrue(e.getMessage().startsWith('Invalid JSON'));
        }
    }
}
