public with sharing class TGNPDCL_Fetchfeeders implements Queueable {

    @InvocableMethod(label='Fetch Latest Feeder Records'
                     description='Fetch the latest Period_Start__c for each Feeder_ID__c and upsert into TGNPDCL_Feeder__c.')
    public static void fetchAndUpsert(List<String> dummyInput) {
        // Enqueue an instance of this same class
        System.enqueueJob(new TGNPDCL_Fetchfeeders());
    }

    public void execute(QueueableContext context) {
        // Step 1: Query the source data
        List<forecast_feeder_weather_15day_FW_Mod__dlm> allForecasts = [
            SELECT FEEDER_ID__c, PERIOD_START__c
            FROM forecast_feeder_weather_15day_FW_Mod__dlm
        ];
        if (allForecasts.isEmpty()) {
            System.debug('No forecast records found.');
            return;
        }

        // Step 2: Find the latest records
        Map<String, Date> latestMap = new Map<String, Date>();
        for (forecast_feeder_weather_15day_FW_Mod__dlm rec : allForecasts) {
            if (rec.FEEDER_ID__c == null || rec.PERIOD_START__c == null) continue;
            if (!latestMap.containsKey(rec.FEEDER_ID__c) ||
                rec.PERIOD_START__c > latestMap.get(rec.FEEDER_ID__c)) {
                latestMap.put(rec.FEEDER_ID__c, rec.PERIOD_START__c);
            }
        }
        if (latestMap.isEmpty()) {
            System.debug('No valid forecast data to process.');
            return;
        }

        // Step 3: Prepare the records for upsert
        List<TGNPDCL_Feeder__c> feedersToUpsert = new List<TGNPDCL_Feeder__c>();
        for (String feederId : latestMap.keySet()) {
            feedersToUpsert.add(new TGNPDCL_Feeder__c(
                Feeder_Id__c = feederId,
                Period_Start__c = latestMap.get(feederId)
            ));
        }

        // Step 4: Perform the DML operation
        if (!feedersToUpsert.isEmpty()) {
            try {
                upsert feedersToUpsert Feeder_Id__c;
                System.debug('Upserted ' + feedersToUpsert.size() + ' feeder records.');
            } catch (Exception e) {
                System.debug('Error during upsert: ' + e.getMessage());
            }
        }
    }
}