public with sharing class TGNPDCLV7 {

    @InvocableMethod(
        label='Fetch feeder by ID'
        description='Fetch the latest period_start__c for a specific feeder and upsert into TGNPDCL_Feeder__c.'
    )
    public static void fetchAndEnqueue(List<String> feederIds) {
        if (feederIds != null && !feederIds.isEmpty()) {
            System.enqueueJob(new FetchAndUpsertJob(feederIds[0]));
        }
    }
}
