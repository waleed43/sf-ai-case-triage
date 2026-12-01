import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getTriage from '@salesforce/apex/CaseTriageController.getTriage';
import rerunTriage from '@salesforce/apex/CaseTriageController.rerunTriage';

const POLL_MS = 3000;
const MAX_POLLS = 10;

const PRIORITY_CLASS = {
    High: 'slds-badge slds-theme_error',
    Medium: 'slds-badge slds-theme_warning',
    Low: 'slds-badge slds-theme_success'
};

export default class CaseTriagePanel extends LightningElement {
    @api recordId;

    triage;
    error;
    isRunning = false;
    wiredResult;
    pollCount = 0;
    pollTimer;

    @wire(getTriage, { caseId: '$recordId' })
    wiredTriage(result) {
        this.wiredResult = result;
        if (result.data) {
            this.triage = result.data;
            this.error = undefined;
        } else if (result.error) {
            this.error = this.reduceError(result.error);
            this.triage = undefined;
        }
    }

    get hasTriage() {
        return !!this.triage;
    }
    get isQueued() {
        return this.triage?.AI_Triage_Status__c === 'Queued';
    }
    get isFallback() {
        return this.triage?.AI_Triage_Status__c === 'Rules';
    }
    get isAi() {
        return this.triage?.AI_Triage_Status__c === 'AI';
    }
    get priorityClass() {
        return PRIORITY_CLASS[this.triage?.Priority] || 'slds-badge';
    }
    get sentimentLabel() {
        return this.triage?.AI_Sentiment__c || 'Unknown';
    }
    get categoryLabel() {
        return this.triage?.AI_Category__c || '—';
    }
    get rerunDisabled() {
        return this.isRunning || this.isQueued;
    }

    async handleRerun() {
        this.isRunning = true;
        try {
            await rerunTriage({ caseId: this.recordId });
            this.toast('Triage queued', 'The AI is reading this Case. The panel refreshes automatically.', 'info');
            await refreshApex(this.wiredResult);
            this.startPolling();
        } catch (e) {
            this.toast('Could not re-run triage', this.reduceError(e), 'error');
        } finally {
            this.isRunning = false;
        }
    }

    handleRefresh() {
        return refreshApex(this.wiredResult);
    }

    startPolling() {
        this.stopPolling();
        this.pollCount = 0;
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.pollTimer = setInterval(async () => {
            this.pollCount += 1;
            await refreshApex(this.wiredResult);
            if (!this.isQueued || this.pollCount >= MAX_POLLS) {
                this.stopPolling();
            }
        }, POLL_MS);
    }

    stopPolling() {
        if (this.pollTimer) {
            clearInterval(this.pollTimer);
            this.pollTimer = undefined;
        }
    }

    disconnectedCallback() {
        this.stopPolling();
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    reduceError(error) {
        if (Array.isArray(error?.body)) {
            return error.body.map((e) => e.message).join(', ');
        }
        return error?.body?.message || error?.message || 'Unknown error';
    }
}
