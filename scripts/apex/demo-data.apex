// Clearly fake demo data. Every record name starts with "Demo".
// Run with: sf apex run --file scripts/apex/demo-data.apex
List<Account> accs = new List<Account>{
    new Account(
        Name = 'Demo - Northwind Traders',
        Industry = 'Retail',
        Rating = 'Warm',
        Website = 'https://www.northwind.example/'
    ),
    new Account(Name = 'Demo - Contoso Health', Industry = 'Healthcare', Rating = 'Warm', Website = 'contoso.example'),
    new Account(
        Name = 'Demo - Fabrikam Logistics',
        Industry = 'Transportation',
        Rating = 'Cold',
        Website = 'HTTP://Fabrikam.example'
    ),
    new Account(Name = 'Demo - Tailspin Software', Industry = 'Technology', Rating = 'Warm')
};
insert accs;

// Cases (AI Case Triage). No LLM key is configured, so the Queueable falls back to rules.
insert new List<Case>{
    new Case(
        Subject = 'Demo: Checkout page is down for all users',
        Description = 'Urgent - customers cannot pay, outage since 9am.',
        Origin = 'Phone',
        AccountId = accs[0].Id
    ),
    new Case(
        Subject = 'Demo: Export to CSV failed',
        Description = 'The export button shows an error and the file is empty.',
        Origin = 'Email',
        AccountId = accs[1].Id
    ),
    new Case(
        Subject = 'Demo: How do I change my invoice address?',
        Description = 'Where can I update the billing address on future invoices?',
        Origin = 'Web',
        AccountId = accs[2].Id
    ),
    new Case(
        Subject = 'Demo: App is slow after the update',
        Description = 'Pages take 10 seconds to load since yesterday.',
        Origin = 'Chat',
        AccountId = accs[3].Id
    )
};
