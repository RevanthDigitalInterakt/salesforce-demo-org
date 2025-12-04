public with sharing class TGNPDCLV4 {
    
    private static final Integer BATCH_SIZE = 200;
    private static final Integer AGGREGATE_QUERY_LIMIT = 50000; // Safe limit for aggregate queries
    
    /**
     * Entry point for Flow / Scheduler
     */

    @InvocableMethod(
        label='Update All Feeders from DMO (V4)'
        description='Fetches all feeders from Prediction DMO and upserts latest data to TGNPDCL_Feeder__c'
    )
    public static void updateAllFeeders(List<String> dummyInput) {
        processAllFeeders();
    }
    
    /**
     * Main execution method - can be called from anonymous apex
     */
    public static void processAllFeeders() {
        System.debug('=== TGNPDCLV4.processAllFeeders started ===');
        
        // STEP 1: Fetch all feeders with their latest date in one grouped query
        Map<String, Date> feederToLatestDate = new Map<String, Date>();
        Integer queryCount = 0;
        
        try {
            // Add LIMIT to prevent query timeout
            for (AggregateResult ar : [
                SELECT KQ_FEEDER_ID__c feederId, MAX(period_start__c) latestDate
                FROM Prediction_Test_SeptOct__dlm
                WHERE KQ_FEEDER_ID__c != null
                GROUP BY KQ_FEEDER_ID__c
                LIMIT :AGGREGATE_QUERY_LIMIT
            ]) {
                String feederId = (String)ar.get('feederId');
                Date latestDate = (Date)ar.get('latestDate');
                
                if (feederId != null && latestDate != null) {
                    feederToLatestDate.put(feederId, latestDate);
                    queryCount++;
                }
            }
            
            System.debug('Successfully queried ' + queryCount + ' feeders from aggregate query.');
        } catch (Exception e) {
            System.debug('ERROR querying feeders: ' + e.getMessage());
            System.debug('Stack trace: ' + e.getStackTraceString());
            return;
        }
        
        if (feederToLatestDate.isEmpty()) {
            System.debug('No feeders found in DMO.');
            return;
        }
        
        List<String> allFeederIds = new List<String>(feederToLatestDate.keySet());
        System.debug('Found ' + allFeederIds.size() + ' feeders with latest period_start__c.');
        System.debug('Starting queueable processing with batch size: ' + BATCH_SIZE);
        
        // STEP 2: Launch queueable batch processing
        try {
            System.enqueueJob(new FeederBatchProcessor(allFeederIds, feederToLatestDate, 0));
            System.debug('=== Batch processing enqueued for ' + allFeederIds.size() + ' feeders ===');
        } catch (Exception e) {
            System.debug('ERROR enqueuing job: ' + e.getMessage());
            System.debug('Stack trace: ' + e.getStackTraceString());
        }
    }
    
    /**
     * Queueable to process feeders in batches and chain jobs
     */
    public class FeederBatchProcessor implements Queueable {
        private List<String> allFeederIds;
        private Map<String, Date> feederToLatestDate;
        private Integer currentBatchIndex;
        
        public FeederBatchProcessor(List<String> feederIds, Map<String, Date> feederDateMap, Integer batchIndex) {
            this.allFeederIds = feederIds;
            this.feederToLatestDate = feederDateMap;
            this.currentBatchIndex = batchIndex;
        }
        
        public void execute(QueueableContext context) {
            System.debug('=== Executing batch ' + currentBatchIndex + ' ===');
            
            Integer startIndex = currentBatchIndex * BATCH_SIZE;
            Integer endIndex = Math.min(startIndex + BATCH_SIZE, allFeederIds.size());
            
            System.debug('Batch ' + currentBatchIndex + ' processing indices: ' + startIndex + ' to ' + (endIndex - 1));
            System.debug('Total feeders: ' + allFeederIds.size() + ', Remaining: ' + (allFeederIds.size() - endIndex));
            
            List<String> currentBatch = new List<String>();
            for (Integer i = startIndex; i < endIndex; i++) {
                currentBatch.add(allFeederIds[i]);
            }
            
            try {
                processBatch(currentBatch);
                System.debug('Batch ' + currentBatchIndex + ' completed successfully.');
            } catch (Exception e) {
                System.debug('ERROR in batch ' + currentBatchIndex + ': ' + e.getMessage());
                System.debug('Stack trace: ' + e.getStackTraceString());
                // Continue to next batch even if this one fails
            }
            
            // Chain next batch if more records exist
            if (endIndex < allFeederIds.size()) {
                try {
                    System.debug('Enqueueing batch ' + (currentBatchIndex + 1));
                    System.enqueueJob(new FeederBatchProcessor(allFeederIds, feederToLatestDate, currentBatchIndex + 1));
                } catch (Exception e) {
                    System.debug('ERROR chaining next batch: ' + e.getMessage());
                    System.debug('Processing stopped at batch ' + currentBatchIndex);
                }
            } else {
                System.debug('=== ALL BATCHES COMPLETED ===');
                System.debug('Total feeders processed: ' + allFeederIds.size());
                System.debug('Total batches: ' + (currentBatchIndex + 1));
            }
        }
        
        private void processBatch(List<String> feederIds) {
            fetchAndUpsertInternal(feederIds, feederToLatestDate);
        }
    }
    
    
    private static void fetchAndUpsertInternal(List<String> feederIds, Map<String, Date> feederToLatestDate) {
        System.debug('>> Fetching predictions for ' + feederIds.size() + ' feeders.');
        
        if (feederIds.isEmpty()) {
            System.debug('No feeder IDs provided to process.');
            return;
        }
        
        // STEP 1: Fetch latest prediction records
        Map<String, Prediction_Test_SeptOct__dlm> latestRecordsMap = new Map<String, Prediction_Test_SeptOct__dlm>();
        Integer recordsQueried = 0;
        
        try {
            for (Prediction_Test_SeptOct__dlm rec : [
                SELECT KQ_FEEDER_ID__c,
                       target_high_risk_next_cycle_prediction__c,
                       period_start__c
                FROM Prediction_Test_SeptOct__dlm
                WHERE KQ_FEEDER_ID__c IN :feederIds
                AND period_start__c IN :feederToLatestDate.values()
            ]) {
                recordsQueried++;
                Date expectedDate = feederToLatestDate.get(rec.KQ_FEEDER_ID__c);
                
                if (rec.period_start__c == expectedDate) {
                    latestRecordsMap.put(rec.KQ_FEEDER_ID__c, rec);
                }
            }
            
            System.debug('>> Queried ' + recordsQueried + ' records, matched ' + latestRecordsMap.size() + ' with latest dates.');
        } catch (Exception e) {
            System.debug('ERROR fetching prediction records: ' + e.getMessage());
            System.debug('Stack trace: ' + e.getStackTraceString());
            return;
        }
        
        if (latestRecordsMap.isEmpty()) {
            System.debug('>> No matching records found for this batch.');
            return;
        }
        
        // STEP 2: Prepare upsert records
        List<TGNPDCL_Feeder__c> feedersToUpsert = new List<TGNPDCL_Feeder__c>();
        for (String feederId : latestRecordsMap.keySet()) {
            Prediction_Test_SeptOct__dlm rec = latestRecordsMap.get(feederId);
            feedersToUpsert.add(new TGNPDCL_Feeder__c(
                Feeder_Id__c         = rec.KQ_FEEDER_ID__c,
                Name                 = rec.KQ_FEEDER_ID__c,
                Feeder_Risk_Score__c = rec.target_high_risk_next_cycle_prediction__c,
                Period_Start__c      = rec.period_start__c
            ));
        }
        
        System.debug('>> Prepared ' + feedersToUpsert.size() + ' records for upsert.');
        
        // STEP 3: Bulk upsert
        try {
            Database.UpsertResult[] results = Database.upsert(
                feedersToUpsert,
                TGNPDCL_Feeder__c.Feeder_Id__c,
                false
            );
            
            Integer successCount = 0, insertCount = 0, updateCount = 0, errorCount = 0;
            for (Integer i = 0; i < results.size(); i++) {
                if (results[i].isSuccess()) {
                    successCount++;
                    if (results[i].isCreated()) {
                        insertCount++;
                    } else {
                        updateCount++;
                    }
                } else {
                    errorCount++;
                    for (Database.Error err : results[i].getErrors()) {
                        System.debug('!! Upsert error for feeder ' + feedersToUpsert[i].Feeder_Id__c + ': ' + err.getMessage());
                    }
                }
            }
            
            System.debug('>> BATCH COMPLETE: ' + successCount + ' success (' + insertCount + ' inserted, ' + updateCount + ' updated), ' + errorCount + ' errors.');
        } catch (Exception e) {
            System.debug('ERROR during upsert: ' + e.getMessage());
            System.debug('Stack trace: ' + e.getStackTraceString());
        }
    }
    
    // ============================================
    // TEST HELPERS
    // ============================================
    
    /**
     * Test with small batch - can be called from anonymous apex
     */
    public static void testSmallBatch() {
        System.debug('=== Testing with small batch (10 feeders) ===');
        List<String> testIds = new List<String>();
        Map<String, Date> feederToLatestDate = new Map<String, Date>();
        
        try {
            for (AggregateResult ar : [
                SELECT KQ_FEEDER_ID__c feederId, MAX(period_start__c) latestDate
                FROM Prediction_Test_SeptOct__dlm
                WHERE KQ_FEEDER_ID__c != null
                GROUP BY KQ_FEEDER_ID__c
                LIMIT 10
            ]) {
                String fid = (String)ar.get('feederId');
                Date dt = (Date)ar.get('latestDate');
                
                if (fid != null && dt != null) {
                    testIds.add(fid);
                    feederToLatestDate.put(fid, dt);
                }
            }
            
            if (testIds.isEmpty()) {
                System.debug('No test data found.');
                return;
            }
            
            System.debug('Testing with ' + testIds.size() + ' feeders.');
            fetchAndUpsertInternal(testIds, feederToLatestDate);
            System.debug('=== Test complete ===');
        } catch (Exception e) {
            System.debug('ERROR in testSmallBatch: ' + e.getMessage());
            System.debug('Stack trace: ' + e.getStackTraceString());
        }
    }
}