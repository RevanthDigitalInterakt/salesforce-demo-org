// Future class for DML
public class UpdateFeedersAsyncFuture {

    @future
    public static void upsertFeeders(List<String> feederIds, List<String> periodStrings) {
        if (feederIds == null || feederIds.isEmpty()) return;

        List<TGNPDCL_Feeder__c> feedersToUpsert = new List<TGNPDCL_Feeder__c>();
        for (Integer i = 0; i < feederIds.size(); i++) {
            feedersToUpsert.add(new TGNPDCL_Feeder__c(
                Feeder_Id__c = feederIds[i],
                Period_Start__c = Date.valueOf(periodStrings[i])
            ));
        }

        upsert feedersToUpsert Feeder_Id__c;
    }
}