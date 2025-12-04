public class FeederUpdateJob implements Queueable {

    private final Map<String, Date> feederData;

    public FeederUpdateJob(Map<String, Date> feederToPeriodMap) {
        this.feederData = feederToPeriodMap;
    }

    public void execute(QueueableContext context) {
        if (feederData == null || feederData.isEmpty()) return;

        List<TGNPDCL_Feeder__c> feedersToUpsert = new List<TGNPDCL_Feeder__c>();
        for (String feederId : feederData.keySet()) {
            feedersToUpsert.add(new TGNPDCL_Feeder__c(
                Feeder_Id__c = feederId,
                Period_Start__c = feederData.get(feederId)
            ));
        }

        if (!feedersToUpsert.isEmpty()) {
            // External ID (Feeder_Id__c) ensures update vs insert
            upsert feedersToUpsert Feeder_Id__c;
        }
    }
}