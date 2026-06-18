public with sharing class SlaEvaluationScheduler implements Schedulable {
    public void execute(SchedulableContext sc) {
        Database.executeBatch(new SlaEvaluationBatch(), 200);
    }
}