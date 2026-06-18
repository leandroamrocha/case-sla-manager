public with sharing class CaseSlaController {

    @AuraEnabled(cacheable=true)
    public static List<CaseWrapper> getOpenCasesByRisk() {
        List<Case> cases = [
            SELECT Id, CaseNumber, Subject, Priority, Status,
                   Priority_Score__c, SLA_Target__c, SLA_Status__c,
                   SLA_Status_Live__c, Is_Escalated__c, Account.Name
            FROM Case
            WHERE IsClosed = false AND SLA_Target__c != null
            ORDER BY Priority_Score__c DESC NULLS LAST, SLA_Target__c ASC
            LIMIT 200
        ];

        List<CaseWrapper> result = new List<CaseWrapper>();
        for (Case c : cases) {
            result.add(new CaseWrapper(c));
        }
        return result;
    }

    public class CaseWrapper {
        @AuraEnabled public Id caseId;
        @AuraEnabled public String caseNumber;
        @AuraEnabled public String subject;
        @AuraEnabled public String accountName;
        @AuraEnabled public String priority;
        @AuraEnabled public Decimal priorityScore;
        @AuraEnabled public DateTime slaTarget;
        @AuraEnabled public String slaStatusLive;
        @AuraEnabled public Boolean isEscalated;

        public CaseWrapper(Case c) {
            this.caseId = c.Id;
            this.caseNumber = c.CaseNumber;
            this.subject = c.Subject;
            this.accountName = c.Account != null ? c.Account.Name : null;
            this.priority = c.Priority;
            this.priorityScore = c.Priority_Score__c;
            this.slaTarget = c.SLA_Target__c;
            this.slaStatusLive = c.SLA_Status_Live__c;
            this.isEscalated = c.Is_Escalated__c;
        }
    }
}