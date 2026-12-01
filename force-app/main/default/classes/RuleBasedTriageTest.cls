@IsTest
private class RuleBasedTriageTest {
    private static String priorityFor(String subject, String description, String origin) {
        Case c = new Case(Subject = subject, Description = description, Origin = origin);
        return RuleBasedTriage.triage(c, 'test').priority;
    }

    @IsTest
    static void highKeywords() {
        Assert.areEqual('High', priorityFor('Site is DOWN', null, 'Web'));
        Assert.areEqual('High', priorityFor('Outage', 'everything stopped', 'Email'));
        Assert.areEqual('High', priorityFor('Need help', 'This is urgent please', 'Web'));
    }

    @IsTest
    static void wordBoundariesAvoidFalsePositives() {
        Assert.areEqual('Low', priorityFor('Download link', 'Where can I download the shutdown guide?', 'Web'));
    }

    @IsTest
    static void mediumKeywords() {
        Assert.areEqual('Medium', priorityFor('Error on save', null, 'Web'));
        Assert.areEqual('Medium', priorityFor(null, 'The page is very slow', 'Email'));
    }

    @IsTest
    static void defaultIsLow() {
        Assert.areEqual('Low', priorityFor('How do I add a user?', null, 'Email'));
        Assert.areEqual('Low', priorityFor(null, null, null));
    }

    @IsTest
    static void phoneOriginBumpsOneLevel() {
        Assert.areEqual('Medium', priorityFor('How do I add a user?', null, 'Phone'));
        Assert.areEqual('High', priorityFor('Error on save', null, 'Phone'));
        Assert.areEqual('High', priorityFor('Outage', null, 'Phone'), 'High stays High');
    }

    @IsTest
    static void resultIsMarkedAsRules() {
        TriageResult r = RuleBasedTriage.triage(new Case(Subject = 'x'), 'LLM returned HTTP 503');
        Assert.areEqual(TriageResult.SOURCE_RULES, r.source);
        Assert.areEqual('LLM returned HTTP 503', r.error);
        Assert.areEqual('Unclassified', r.category);
    }
}
