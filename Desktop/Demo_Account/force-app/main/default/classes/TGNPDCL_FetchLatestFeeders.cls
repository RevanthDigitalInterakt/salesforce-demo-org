public with sharing class TGNPDCL_FetchLatestFeeders {

    @InvocableMethod(label='Fetch Latest Feeder Records'
                     description='Fetch the latest Period_Start__c for each Feeder_ID__c and upsert into TGNPDCL_Feeder__c.')
    public static void fetchAndUpsert(List<String> dummyInput) {
        // 1. Fetch all forecast records
        List<forecast_feeder_weather_15day_FW_Mod__dlm> allForecasts = [
            SELECT FEEDER_ID__c, PERIOD_START__c
            FROM forecast_feeder_weather_15day_FW_Mod__dlm
        ];
        if (allForecasts.isEmpty()) return;

        // 2. Find the latest period for each feeder (brute force)
        Map<String, Date> latestMap = new Map<String, Date>();
        for (forecast_feeder_weather_15day_FW_Mod__dlm rec : allForecasts) {
            if (rec.FEEDER_ID__c == null || rec.PERIOD_START__c == null) continue;
            if (!latestMap.containsKey(rec.FEEDER_ID__c) || 
                rec.PERIOD_START__c > latestMap.get(rec.FEEDER_ID__c)) {
                latestMap.put(rec.FEEDER_ID__c, rec.PERIOD_START__c);
            }
        }
        if (latestMap.isEmpty()) return;

        // 3. Prepare feeder records for upsert
        List<TGNPDCL_Feeder__c> feedersToUpsert = new List<TGNPDCL_Feeder__c>();
        for (String feederId : latestMap.keySet()) {
            feedersToUpsert.add(new TGNPDCL_Feeder__c(
                Feeder_Id__c = feederId,
                Period_Start__c = latestMap.get(feederId)
            ));
        }

        // 4. Upsert directly (brute force, no async)
        if (!feedersToUpsert.isEmpty()) {
            upsert feedersToUpsert Feeder_Id__c;
        }
    }
}