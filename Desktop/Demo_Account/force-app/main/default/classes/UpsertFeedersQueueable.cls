public with sharing class UpsertFeedersQueueable implements Queueable {
    private List<TGNPDCL_Feeder__c> feeders;

    public UpsertFeedersQueueable(List<TGNPDCL_Feeder__c> feedersToUpsert) {
        this.feeders = (feedersToUpsert == null) ? new List<TGNPDCL_Feeder__c>() : feedersToUpsert;
    }

    public void execute(QueueableContext context) {
        if (feeders.isEmpty()) {
            System.debug('No feeders to upsert.');
            return;
        }
        try {
            upsert feeders;
            System.debug('Upserted feeders: ' + feeders.size());
        } catch (Exception e) {
            System.debug('Error during upsert: ' + e.getMessage());
        }
    }
}