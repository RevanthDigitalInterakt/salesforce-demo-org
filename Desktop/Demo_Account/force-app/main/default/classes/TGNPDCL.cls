public with sharing class TGNPDCL {

    @InvocableMethod(
        label='Fetch feeders'
        description='Fetch latest period_start__c per feeder and upsert into TGNPDCL_Feeder__c asynchronously.'
    )
    public static void fetchAndUpsert(List<String> dummyInput) {
        System.debug('=== TGNPDCL fetchAndUpsert called with dummyInput: ' + dummyInput + ' ===');
        fetchAndUpsertAsync();
    }

    @future
    private static void fetchAndUpsertAsync() {
        fetchAndUpsertInternal();
    }

    // NEW synchronous method for testing
    public static void fetchAndUpsertSync() {
        System.debug('=== TGNPDCL fetchAndUpsertSync started ===');
        fetchAndUpsertInternal();
        System.debug('=== TGNPDCL fetchAndUpsertSync finished ===');
    }

    // INTERNAL logic shared by both @future and sync methods
    private static void fetchAndUpsertInternal() {
        System.debug('=== TGNPDCL fetchAndUpsertInternal started ===');

        // STEP 1: Aggregate latest period per feeder
        List<AggregateResult> agg = [
            SELECT KQ_FEEDER_ID__c feederId, MAX(period_start__c) maxDate
            FROM feeder_forecast_15day_prediction__dlm
            GROUP BY KQ_FEEDER_ID__c
        ];
        System.debug('Aggregate results: ' + agg);

        Map<String, Date> feederLatest = new Map<String, Date>();
        for (AggregateResult ar : agg) {
            feederLatest.put((String)ar.get('feederId'), (Date)ar.get('maxDate'));
        }
        System.debug('Latest period per feeder map: ' + feederLatest);

        // STEP 2: Query the actual latest records
        List<feeder_forecast_15day_prediction__dlm> allLatest = [
            SELECT KQ_FEEDER_ID__c, target_high_risk_next_cycle_prediction__c, period_start__c
            FROM feeder_forecast_15day_prediction__dlm
            WHERE KQ_FEEDER_ID__c IN :feederLatest.keySet()
        ];
        System.debug('All latest records fetched: ' + allLatest);

        // STEP 3: Filter to only the latest per feeder
        List<TGNPDCL_Feeder__c> feedersToUpsert = new List<TGNPDCL_Feeder__c>();
        for (feeder_forecast_15day_prediction__dlm rec : allLatest) {
            if (rec.period_start__c == feederLatest.get(rec.KQ_FEEDER_ID__c)) {
                feedersToUpsert.add(new TGNPDCL_Feeder__c(
                    Feeder_Id__c         = rec.KQ_FEEDER_ID__c,
                    Feeder_Risk_Score__c = rec.target_high_risk_next_cycle_prediction__c,
                    Period_Start__c      = rec.period_start__c
                ));
            }
        }
        System.debug('Prepared feeders to upsert: ' + feedersToUpsert);

        // STEP 4: Upsert using Feeder_Id__c as external ID
        if (!feedersToUpsert.isEmpty()) {
            upsert feedersToUpsert Feeder_Id__c;
            System.debug('Upsert completed successfully for ' + feedersToUpsert.size() + ' records.');
        } else {
            System.debug('No feeders to upsert.');
        }

        System.debug('=== TGNPDCL fetchAndUpsertInternal finished ===');
    }
}