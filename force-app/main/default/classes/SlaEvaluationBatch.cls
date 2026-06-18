public with sharing class SlaEvaluationBatch implements Database.Batchable<SObject> {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        // Casos abertos com SLA definido
        return Database.getQueryLocator([
            SELECT Id, SLA_Target__c, SLA_Status__c, CreatedDate, Is_Escalated__c
            FROM Case
            WHERE IsClosed = false AND SLA_Target__c != null
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Case> scope) {
        List<Case> toUpdate = new List<Case>();
        Set<Id> toEscalate = new Set<Id>();
        DateTime now = System.now();

        for (Case c : scope) {
            String newStatus = computeStatus(c, now);

            if (c.SLA_Status__c != newStatus) {
                c.SLA_Status__c = newStatus;
                toUpdate.add(c);
            }

            // Escala quem entrou em risco ou estourou e ainda nao foi escalado
            if ((newStatus == 'At Risk' || newStatus == 'Breached') && !c.Is_Escalated__c) {
                toEscalate.add(c.Id);
            }
        }

        if (!toUpdate.isEmpty()) {
            TriggerHandler.bypass('CaseTriggerHandler');
            update toUpdate;
            TriggerHandler.clearBypass('CaseTriggerHandler');
        }

        // Dispara o escalonamento de forma assincrona e desacoplada
        if (!toEscalate.isEmpty() && !Test.isRunningTest()) {
            System.enqueueJob(new CaseEscalationQueueable(toEscalate));
        } else if (!toEscalate.isEmpty()) {
            // Em teste, executa direto para poder validar (enqueue dentro de batch tem limites)
            new CaseEscalationQueueable(toEscalate).execute(null);
        }
    }

    public void finish(Database.BatchableContext bc) {
        System.debug('SlaEvaluationBatch concluido.');
    }

    // Mesma logica do formula, em Apex, para o status oficial
    private String computeStatus(Case c, DateTime now) {
        if (c.SLA_Target__c == null) return 'On Track';
        if (now > c.SLA_Target__c) return 'Breached';

        Long totalMs = c.SLA_Target__c.getTime() - c.CreatedDate.getTime();
        Long remainingMs = c.SLA_Target__c.getTime() - now.getTime();

        if (totalMs > 0 && remainingMs <= (totalMs * 0.25)) {
            return 'At Risk';
        }
        return 'On Track';
    }
}