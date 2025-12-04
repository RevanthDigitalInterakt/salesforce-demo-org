public class FetchAndUpsertJob implements Queueable, Database.AllowsCallouts {

    private String feederId;

    public FetchAndUpsertJob(String feederId) {
        this.feederId = feederId;
    }

    public void execute(QueueableContext qc) {

        System.debug('=== Queueable started for feederId: ' + feederId + ' ===');

        try {
            // STEP 1: latest period for feeder
            AggregateResult agg = [
                SELECT KQ_FEEDER_ID__c feederId, MAX(period_start__c) maxDate
                FROM Prediction_Test_SeptOct__dlm
                WHERE KQ_FEEDER_ID__c = :feederId
                GROUP BY KQ_FEEDER_ID__c
            ];

            Date latestDate = (Date)agg.get('maxDate');

            // STEP 2: fetch latest record
            List<Prediction_Test_SeptOct__dlm> latestRecords = [
                SELECT KQ_FEEDER_ID__c,
                    target_high_risk_next_cycle_prediction__c,
                    period_start__c
                FROM Prediction_Test_SeptOct__dlm
                WHERE KQ_FEEDER_ID__c = :feederId
                AND period_start__c = :latestDate
            ];

            if (latestRecords.isEmpty()) {
                System.debug('No record found for feeder ' + feederId);
                return;
            }

            Prediction_Test_SeptOct__dlm rec = latestRecords[0];

            // STEP 3: upsert into feeder object
            TGNPDCL_Feeder__c feederToUpsert = new TGNPDCL_Feeder__c(
                Feeder_Id__c         = rec.KQ_FEEDER_ID__c,
                Name                 = rec.KQ_FEEDER_ID__c,
                Feeder_Risk_Score__c = rec.target_high_risk_next_cycle_prediction__c,
                Period_Start__c      = rec.period_start__c
            );

            upsert feederToUpsert Feeder_Id__c;

            System.debug('=== Upsert complete for feederId: ' + feederId + ' ===');
            
        } catch (Exception e) {
            System.debug('ERROR in FetchAndUpsertJob: ' + e.getMessage());
            System.debug('Stack trace: ' + e.getStackTraceString());
            // Consider logging to a custom error object for monitoring
        }
    }
}