public with sharing class tgnpdclv2 {

    @InvocableMethod(
        label='Fetch feeder by ID'
        description='Fetch the latest period_start__c for a specific feeder and upsert into TGNPDCL_Feeder__c asynchronously.'
    )
    public static void fetchAndUpsert(List<String> feederIds) {
        System.debug('=== TGNPDCL.fetchAndUpsert called with feederIds: ' + feederIds + ' ===');
        if (feederIds != null && !feederIds.isEmpty()) {
            // For now, handle only the first feeder ID from the list
            fetchAndUpsertAsync(feederIds[0]);
        }
    }

    @future
    private static void fetchAndUpsertAsync(String feederId) {
        fetchAndUpsertInternal(feederId);
    }

    // Synchronous method for testing
    public static void fetchAndUpsertSync(String feederId) {
        System.debug('=== TGNPDCL.fetchAndUpsertSync started for feederId: ' + feederId + ' ===');
        fetchAndUpsertInternal(feederId);
        System.debug('=== TGNPDCL.fetchAndUpsertSync finished ===');
    }

    // Internal logic shared by both @future and sync methods
    private static void fetchAndUpsertInternal(String feederId) {
        System.debug('=== TGNPDCL.fetchAndUpsertInternal started for feederId: ' + feederId + ' ===');

        // STEP 1: Get the latest period for this feeder
        AggregateResult agg = [
            SELECT KQ_FEEDER_ID__c feederId, MAX(period_start__c) maxDate
            FROM feeder_forecast_15day_prediction__dlm
            WHERE KQ_FEEDER_ID__c = :feederId
            GROUP BY KQ_FEEDER_ID__c
        ];
        Date latestDate = (Date)agg.get('maxDate');
        System.debug('Latest period for feeder ' + feederId + ' is ' + latestDate);

        // STEP 2: Fetch the latest record for this feeder
        List<feeder_forecast_15day_prediction__dlm> latestRecords = [
            SELECT KQ_FEEDER_ID__c, target_high_risk_next_cycle_prediction__c, period_start__c
            FROM feeder_forecast_15day_prediction__dlm
            WHERE KQ_FEEDER_ID__c = :feederId
            AND period_start__c = :latestDate
        ];
        System.debug('Fetched records: ' + latestRecords);

        // STEP 3: Prepare the feeder for upsert
        if (!latestRecords.isEmpty()) {
            feeder_forecast_15day_prediction__dlm rec = latestRecords[0];
            TGNPDCL_Feeder__c feederToUpsert = new TGNPDCL_Feeder__c(
                Feeder_Id__c         = rec.KQ_FEEDER_ID__c,
                Name         = rec.KQ_FEEDER_ID__c,
                Feeder_Risk_Score__c = rec.target_high_risk_next_cycle_prediction__c,
                Period_Start__c      = rec.period_start__c
            );

            // STEP 4: Upsert using Feeder_Id__c as external ID
            upsert feederToUpsert Feeder_Id__c;
            System.debug('Upsert completed successfully for feederId: ' + feederId);
        } else {
            System.debug('No latest record found for feederId: ' + feederId);
        }

        System.debug('=== TGNPDCL.fetchAndUpsertInternal finished ===');
    }
}