@IsTest
private class CaseTriageTest {
    private static Case newCase(String subject, String description, String origin) {
        return new Case(Subject = subject, Description = description, Origin = origin, Status = 'New');
    }

    private static Case reload(Id caseId) {
        return [
            SELECT
                Priority,
                AI_Summary__c,
                AI_Category__c,
                AI_Sentiment__c,
                AI_Triage_Status__c,
                AI_Triage_Error__c,
                AI_Last_Triaged__c
            FROM Case
            WHERE Id = :caseId
        ];
    }

    @IsTest
    static void insertRunsAsyncLlmTriage() {
        LlmCalloutMock mock = LlmCalloutMock.success('high', 'Login', 'negative');
        Test.setMock(HttpCalloutMock.class, mock);

        Case c = newCase('Cannot log in', 'Password reset did not work', 'Web');
        Test.startTest();
        insert c;
        Assert.areEqual('Queued', reload(c.Id).AI_Triage_Status__c, 'Status is Queued until the job runs');
        Test.stopTest();

        Case result = reload(c.Id);
        Assert.areEqual('AI', result.AI_Triage_Status__c);
        Assert.areEqual('High', result.Priority, 'Priority is normalised to the picklist value');
        Assert.areEqual('Login', result.AI_Category__c);
        Assert.areEqual('Negative', result.AI_Sentiment__c);
        Assert.isNotNull(result.AI_Summary__c);
        Assert.isNull(result.AI_Triage_Error__c);
        Assert.isNotNull(result.AI_Last_Triaged__c);
        Assert.areEqual(1, mock.calls);
        Assert.areEqual('callout:LLM_API/v1/chat/completions', mock.lastRequest.getEndpoint());
        Assert.isNull(
            mock.lastRequest.getHeader('Authorization'),
            'Apex never sets the key; the External Credential does'
        );
    }

    @IsTest
    static void invalidJsonFallsBackToRules() {
        Test.setMock(HttpCalloutMock.class, LlmCalloutMock.withContent('Sure! Here is the triage: priority high'));
        Case c = newCase('Production is down', 'Whole site outage since 9am', 'Email');
        Test.startTest();
        insert c;
        Test.stopTest();

        Case result = reload(c.Id);
        Assert.areEqual('Rules', result.AI_Triage_Status__c);
        Assert.areEqual('High', result.Priority, 'down/outage keywords give High');
        Assert.areEqual('Unclassified', result.AI_Category__c);
        Assert.isTrue(result.AI_Triage_Error__c.startsWith('Invalid JSON'), result.AI_Triage_Error__c);
    }

    @IsTest
    static void unknownPriorityFallsBackToRules() {
        Test.setMock(HttpCalloutMock.class, LlmCalloutMock.success('Super-High', 'Bug', 'Neutral'));
        Case c = newCase('Report export is slow', 'Takes minutes', 'Web');
        Test.startTest();
        insert c;
        Test.stopTest();

        Case result = reload(c.Id);
        Assert.areEqual('Rules', result.AI_Triage_Status__c);
        Assert.areEqual('Medium', result.Priority, 'slow keyword gives Medium');
    }

    @IsTest
    static void httpErrorFallsBackToRules() {
        Test.setMock(HttpCalloutMock.class, LlmCalloutMock.httpError(500));
        Case c = newCase('Question about invoice', 'When is it due?', 'Phone');
        Test.startTest();
        insert c;
        Test.stopTest();

        Case result = reload(c.Id);
        Assert.areEqual('Rules', result.AI_Triage_Status__c);
        Assert.areEqual('Medium', result.Priority, 'No keyword = Low, Phone origin bumps to Medium');
        Assert.areEqual('LLM returned HTTP 500', result.AI_Triage_Error__c);
    }

    @IsTest
    static void calloutExceptionFallsBackToRules() {
        LlmCalloutMock mock = LlmCalloutMock.success('Low', 'General', 'Neutral');
        mock.throwError = true;
        Test.setMock(HttpCalloutMock.class, mock);
        Case c = newCase('URGENT: cannot pay', null, 'Web');
        Test.startTest();
        insert c;
        Test.stopTest();

        Case result = reload(c.Id);
        Assert.areEqual('Rules', result.AI_Triage_Status__c);
        Assert.areEqual('High', result.Priority);
        Assert.isTrue(result.AI_Triage_Error__c.startsWith('Callout failed'));
    }

    @IsTest
    static void disabledSettingSkipsLlm() {
        LlmCalloutMock mock = LlmCalloutMock.success('Low', 'General', 'Neutral');
        Test.setMock(HttpCalloutMock.class, mock);
        insert new AI_Triage_Settings__c(SetupOwnerId = UserInfo.getOrganizationId(), Disabled__c = true);

        Case c = newCase('Billing question', 'How do I change card?', 'Email');
        Test.startTest();
        insert c;
        Test.stopTest();

        Case result = reload(c.Id);
        Assert.areEqual('Rules', result.AI_Triage_Status__c);
        Assert.areEqual('Low', result.Priority);
        Assert.areEqual(0, mock.calls, 'No callout when AI is disabled');
    }

    @IsTest
    static void bulkInsertIsCappedPerJob() {
        LlmCalloutMock mock = LlmCalloutMock.success('Low', 'General', 'Neutral');
        Test.setMock(HttpCalloutMock.class, mock);
        List<Case> cases = new List<Case>();
        for (Integer i = 0; i < 60; i++) {
            cases.add(newCase('Question ' + i, 'Details', 'Web'));
        }
        Test.startTest();
        insert cases;
        Test.stopTest();

        Assert.areEqual(CaseTriageService.MAX_CASES_PER_JOB, mock.calls);
        Assert.areEqual(
            CaseTriageService.MAX_CASES_PER_JOB,
            [SELECT COUNT() FROM Case WHERE AI_Triage_Status__c = 'AI']
        );
        Assert.areEqual(
            10,
            [SELECT COUNT() FROM Case WHERE AI_Triage_Status__c = 'Queued'],
            'The rest go to a chained job'
        );
    }
    @IsTest
    static void controllerReadsAndRerunsAsPermissionSetUser() {
        Test.setMock(HttpCalloutMock.class, LlmCalloutMock.success('Medium', 'Billing', 'Neutral'));
        User agent = TestUserFactory.createUser('AI_Case_Triage');

        System.runAs(agent) {
            Case c = newCase('Refund', 'Please refund', 'Web');
            c.AI_Triage_Status__c = 'Skipped';
            insert c;

            Assert.areEqual(
                'Skipped',
                CaseTriageController.getTriage(c.Id).AI_Triage_Status__c,
                'Skipped cases are not auto-queued'
            );

            Test.startTest();
            String jobId = CaseTriageController.rerunTriage(c.Id);
            Test.stopTest();

            Assert.isNotNull(jobId);
            Case result = CaseTriageController.getTriage(c.Id);
            Assert.areEqual('AI', result.AI_Triage_Status__c);
            Assert.areEqual('Billing', result.AI_Category__c);
        }
    }

    @IsTest
    static void controllerReturnsNullForMissingCase() {
        User agent = TestUserFactory.createUser('AI_Case_Triage');
        System.runAs(agent) {
            Case c = newCase('Temp', null, 'Web');
            c.AI_Triage_Status__c = 'Skipped';
            insert c;
            Id caseId = c.Id;
            delete c;
            Assert.isNull(CaseTriageController.getTriage(caseId));
        }
    }

    @IsTest
    static void rerunSurfacesErrors() {
        try {
            CaseTriageController.rerunTriage(null);
            Assert.fail('Expected an AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage());
        }
    }
}
