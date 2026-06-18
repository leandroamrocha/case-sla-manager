public with sharing class CaseEscalationQueueable implements Queueable {

    private Set<Id> caseIds;

    public CaseEscalationQueueable(Set<Id> caseIds) {
        this.caseIds = caseIds;
    }

    public void execute(QueueableContext ctx) {
        if (caseIds == null || caseIds.isEmpty()) {
            return;
        }

        List<Case> toEscalate = [
            SELECT Id, Is_Escalated__c, OwnerId, Priority
            FROM Case
            WHERE Id IN :caseIds AND Is_Escalated__c = false
        ];

        for (Case c : toEscalate) {
            c.Is_Escalated__c = true;
            // Eleva a prioridade ao escalar (acao concreta do escalonamento)
            c.Priority = 'High';
        }

        if (!toEscalate.isEmpty()) {
            // Bypass do trigger para evitar reprocessamento de priorizacao
            TriggerHandler.bypass('CaseTriggerHandler');
            update toEscalate;
            TriggerHandler.clearBypass('CaseTriggerHandler');
        }
    }
}