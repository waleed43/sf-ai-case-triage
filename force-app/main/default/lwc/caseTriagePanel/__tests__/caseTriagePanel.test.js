import { createElement } from 'lwc';
import CaseTriagePanel from 'c/caseTriagePanel';
import getTriage from '@salesforce/apex/CaseTriageController.getTriage';
import rerunTriage from '@salesforce/apex/CaseTriageController.rerunTriage';

const TOAST_EVENT = 'lightning__showtoast';

jest.mock(
    '@salesforce/apex/CaseTriageController.getTriage',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/CaseTriageController.rerunTriage', () => ({ default: jest.fn() }), { virtual: true });

const AI_CASE = {
    Id: '500000000000001AAA',
    Priority: 'High',
    AI_Summary__c: 'Customer cannot log in after password reset.',
    AI_Category__c: 'Login',
    AI_Sentiment__c: 'Negative',
    AI_Triage_Status__c: 'AI',
    AI_Last_Triaged__c: '2026-01-01T10:00:00.000Z'
};

const flush = () => Promise.resolve();

function mount() {
    const el = createElement('c-case-triage-panel', { is: CaseTriagePanel });
    el.recordId = AI_CASE.Id;
    document.body.appendChild(el);
    return el;
}

const $ = (el, id) => el.shadowRoot.querySelector(`[data-id="${id}"]`);

describe('c-case-triage-panel', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('renders the AI summary, priority, category and sentiment', async () => {
        const el = mount();
        getTriage.emit(AI_CASE);
        await flush();

        expect($(el, 'summary').textContent).toBe(AI_CASE.AI_Summary__c);
        expect($(el, 'priority').textContent).toBe('High');
        expect($(el, 'priority').className).toContain('slds-theme_error');
        expect($(el, 'category').textContent).toBe('Login');
        expect($(el, 'sentiment').textContent).toBe('Negative');
        expect($(el, 'fallback')).toBeNull();
    });

    it('shows a warning when the rule-based fallback was used', async () => {
        const el = mount();
        getTriage.emit({
            ...AI_CASE,
            AI_Triage_Status__c: 'Rules',
            AI_Sentiment__c: null,
            AI_Category__c: 'Unclassified'
        });
        await flush();

        expect($(el, 'fallback')).not.toBeNull();
        expect($(el, 'sentiment').textContent).toBe('Unknown');
    });

    it('shows a spinner and disables re-run while queued', async () => {
        const el = mount();
        getTriage.emit({ ...AI_CASE, AI_Triage_Status__c: 'Queued' });
        await flush();

        expect($(el, 'queued')).not.toBeNull();
        expect($(el, 'rerun').disabled).toBe(true);
    });

    it('shows the error from the wire', async () => {
        const el = mount();
        getTriage.error({ message: 'Insufficient access' });
        await flush();

        expect($(el, 'error').textContent).toBe('Insufficient access');
    });

    it('re-runs triage and shows an info toast', async () => {
        jest.useFakeTimers();
        rerunTriage.mockResolvedValue('707000000000001AAA');
        const el = mount();
        const toastHandler = jest.fn();
        el.addEventListener(TOAST_EVENT, toastHandler);
        getTriage.emit(AI_CASE);
        await flush();

        $(el, 'rerun').click();
        await flush();
        await flush();
        await flush();

        expect(rerunTriage).toHaveBeenCalledWith({ caseId: AI_CASE.Id });
        expect(toastHandler).toHaveBeenCalled();
        expect(toastHandler.mock.calls[0][0].detail.variant).toBe('info');
        jest.advanceTimersByTime(3000);
        jest.useRealTimers();
    });

    it('shows an error toast when re-run fails', async () => {
        rerunTriage.mockRejectedValue({ body: { message: 'No access' } });
        const el = mount();
        const toastHandler = jest.fn();
        el.addEventListener(TOAST_EVENT, toastHandler);
        getTriage.emit(AI_CASE);
        await flush();

        $(el, 'rerun').click();
        await flush();
        await flush();

        expect(toastHandler.mock.calls[0][0].detail.variant).toBe('error');
        expect(toastHandler.mock.calls[0][0].detail.message).toBe('No access');
    });
});
