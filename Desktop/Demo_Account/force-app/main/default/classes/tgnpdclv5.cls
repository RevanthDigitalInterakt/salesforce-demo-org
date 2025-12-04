/**
 * @description Enhanced version using latest Salesforce best practices
 * @author Modernized for Spring '25
 * @date 2025
 */
public with sharing class tgnpdclv5 {
    
    // Constants
    private static final Integer BATCH_SIZE = 200;
    private static final Integer AGGREGATE_QUERY_LIMIT = 50000;
    private static final Integer MAX_QUERYLOCATOR_RECORDS = 50000000;
    
    // Custom Exception
    public class FeederProcessingException extends Exception {}
    
    /**
     * @description Entry point for Flow / Scheduler
     * @param dummyInput List of strings (unused, required for InvocableMethod)
     */
    @InvocableMethod(
        label='Update All Feeders from DMO (V5)'
        description='Fetches all feeders from Prediction DMO and upserts latest data to TGNPDCL_Feeder__c'
        category='Data Management'
    )
    public static void updateAllFeeders(List<String> dummyInput) {
        processAllFeeders();
    }
    
    /**
     * @description Main execution method - can be called from anonymous apex
     */
    public static void processAllFeeders() {
        System.debug(LoggingLevel.INFO, '=== TGNPDCLV5.processAllFeeders started ===');
        
        try {
            Map<String, Date> feederToLatestDate = getFeederLatestDates();
            
            if (feederToLatestDate.isEmpty()) {
                System.debug(LoggingLevel.WARN, 'No feeders found in DMO.');
                return;
            }
            
            List<String> allFeederIds = new List<String>(feederToLatestDate.keySet());
            System.debug(LoggingLevel.INFO, String.format(
                'Found {0} feeders with latest period_start__c. Starting queueable processing.',
                new List<Object>{ allFeederIds.size() }
            ));
            
            enqueueProcessing(allFeederIds, feederToLatestDate);
            
        } catch (Exception e) {
            handleException('processAllFeeders', e);
        }
    }
    
    /**
     * @description Fetches all feeders with their latest dates using aggregate query
     * @return Map of Feeder ID to latest Date
     */
    @TestVisible
    private static Map<String, Date> getFeederLatestDates() {
        Map<String, Date> feederToLatestDate = new Map<String, Date>();
        
        try {
            for (AggregateResult ar : [
                SELECT KQ_FEEDER_ID__c feederId, 
                       MAX(period_start__c) latestDate
                FROM Prediction_Test_SeptOct__dlm
                WHERE KQ_FEEDER_ID__c != null
                GROUP BY KQ_FEEDER_ID__c
                LIMIT :AGGREGATE_QUERY_LIMIT
            ]) {
                String feederId = String.valueOf(ar.get('feederId'));
                Date latestDate = (Date)ar.get('latestDate');
                
                if (String.isNotBlank(feederId) && latestDate != null) {
                    feederToLatestDate.put(feederId, latestDate);
                }
            }
            
            System.debug(LoggingLevel.INFO, String.format(
                'Successfully queried {0} feeders from aggregate query.',
                new List<Object>{ feederToLatestDate.size() }
            ));
            
        } catch (QueryException qe) {
            handleException('getFeederLatestDates', qe);
            throw qe;
        }
        
        return feederToLatestDate;
    }
    
    /**
     * @description Enqueues the batch processor job
     * @param allFeederIds List of all feeder IDs to process
     * @param feederToLatestDate Map of feeder ID to latest date
     */
    private static void enqueueProcessing(
        List<String> allFeederIds, 
        Map<String, Date> feederToLatestDate
    ) {
        try {
            System.enqueueJob(new FeederBatchProcessor(
                allFeederIds, 
                feederToLatestDate, 
                0
            ));
            
            System.debug(LoggingLevel.INFO, String.format(
                '=== Batch processing enqueued for {0} feeders ===',
                new List<Object>{ allFeederIds.size() }
            ));
            
        } catch (AsyncException ae) {
            handleException('enqueueProcessing', ae);
            throw ae;
        }
    }
    
    /**
     * @description Queueable class to process feeders in batches with chaining
     */
    public class FeederBatchProcessor implements Queueable {
        private final List<String> allFeederIds;
        private final Map<String, Date> feederToLatestDate;
        private final Integer currentBatchIndex;
        
        /**
         * @description Constructor
         * @param feederIds List of all feeder IDs
         * @param feederDateMap Map of feeder ID to latest date
         * @param batchIndex Current batch index
         */
        public FeederBatchProcessor(
            List<String> feederIds, 
            Map<String, Date> feederDateMap, 
            Integer batchIndex
        ) {
            this.allFeederIds = feederIds;
            this.feederToLatestDate = feederDateMap;
            this.currentBatchIndex = batchIndex;
        }
        
        /**
         * @description Execute method for Queueable interface
         * @param context QueueableContext
         */
        public void execute(QueueableContext context) {
            System.debug(LoggingLevel.INFO, String.format(
                '=== Executing batch {0} (Job ID: {1}) ===',
                new List<Object>{ currentBatchIndex, context.getJobId() }
            ));
            
            BatchResult result = processBatch();
            
            if (result.hasMoreRecords) {
                chainNextBatch();
            } else {
                logCompletion();
            }
        }
        
        /**
         * @description Processes the current batch of records
         * @return BatchResult containing processing status
         */
        private BatchResult processBatch() {
            Integer startIndex = currentBatchIndex * BATCH_SIZE;
            Integer endIndex = Math.min(startIndex + BATCH_SIZE, allFeederIds.size());
            
            System.debug(LoggingLevel.DEBUG, String.format(
                'Batch {0} processing indices: {1} to {2}. Total: {3}, Remaining: {4}',
                new List<Object>{
                    currentBatchIndex,
                    startIndex,
                    endIndex - 1,
                    allFeederIds.size(),
                    allFeederIds.size() - endIndex
                }
            ));
            
            List<String> currentBatch = getBatchSlice(startIndex, endIndex);
            
            try {
                fetchAndUpsertInternal(currentBatch, feederToLatestDate);
                System.debug(LoggingLevel.INFO, String.format(
                    'Batch {0} completed successfully.',
                    new List<Object>{ currentBatchIndex }
                ));
            } catch (Exception e) {
                handleException('processBatch ' + currentBatchIndex, e);
                // Continue to next batch even if this one fails
            }
            
            return new BatchResult(endIndex < allFeederIds.size());
        }
        
        /**
         * @description Extracts a slice of feeder IDs for the current batch
         * @param startIndex Starting index
         * @param endIndex Ending index
         * @return List of feeder IDs for this batch
         */
        private List<String> getBatchSlice(Integer startIndex, Integer endIndex) {
            List<String> batch = new List<String>();
            for (Integer i = startIndex; i < endIndex; i++) {
                batch.add(allFeederIds[i]);
            }
            return batch;
        }
        
        /**
         * @description Chains the next batch if more records exist
         */
        private void chainNextBatch() {
            try {
                System.debug(LoggingLevel.INFO, String.format(
                    'Enqueueing batch {0}',
                    new List<Object>{ currentBatchIndex + 1 }
                ));
                
                System.enqueueJob(new FeederBatchProcessor(
                    allFeederIds, 
                    feederToLatestDate, 
                    currentBatchIndex + 1
                ));
                
            } catch (AsyncException ae) {
                handleException('chainNextBatch', ae);
                System.debug(LoggingLevel.ERROR, String.format(
                    'Processing stopped at batch {0}',
                    new List<Object>{ currentBatchIndex }
                ));
            }
        }
        
        /**
         * @description Logs completion of all batches
         */
        private void logCompletion() {
            System.debug(LoggingLevel.INFO, '=== ALL BATCHES COMPLETED ===');
            System.debug(LoggingLevel.INFO, String.format(
                'Total feeders processed: {0}, Total batches: {1}',
                new List<Object>{ allFeederIds.size(), currentBatchIndex + 1 }
            ));
        }
    }
    
    /**
     * @description Inner class to hold batch processing results
     */
    private class BatchResult {
        public Boolean hasMoreRecords { get; private set; }
        
        public BatchResult(Boolean hasMore) {
            this.hasMoreRecords = hasMore;
        }
    }
    
    /**
     * @description Fetches prediction records and upserts to TGNPDCL_Feeder__c
     * @param feederIds List of feeder IDs to process
     * @param feederToLatestDate Map of feeder ID to latest date
     */
    @TestVisible
    private static void fetchAndUpsertInternal(
        List<String> feederIds, 
        Map<String, Date> feederToLatestDate
    ) {
        if (feederIds.isEmpty()) {
            System.debug(LoggingLevel.WARN, 'No feeder IDs provided to process.');
            return;
        }
        
        System.debug(LoggingLevel.DEBUG, String.format(
            '>> Fetching predictions for {0} feeders.',
            new List<Object>{ feederIds.size() }
        ));
        
        Map<String, Prediction_Test_SeptOct__dlm> latestRecordsMap = 
            fetchLatestPredictions(feederIds, feederToLatestDate);
        
        if (latestRecordsMap.isEmpty()) {
            System.debug(LoggingLevel.WARN, '>> No matching records found for this batch.');
            return;
        }
        
        List<TGNPDCL_Feeder__c> feedersToUpsert = prepareFeedersForUpsert(latestRecordsMap);
        performBulkUpsert(feedersToUpsert);
    }
    
    /**
     * @description Fetches latest prediction records from DMO
     * @param feederIds List of feeder IDs
     * @param feederToLatestDate Map of feeder ID to latest date
     * @return Map of feeder ID to latest prediction record
     */
    private static Map<String, Prediction_Test_SeptOct__dlm> fetchLatestPredictions(
        List<String> feederIds,
        Map<String, Date> feederToLatestDate
    ) {
        Map<String, Prediction_Test_SeptOct__dlm> latestRecordsMap = 
            new Map<String, Prediction_Test_SeptOct__dlm>();
        
        try {
            // Using Set for better performance in WHERE IN clause
            Set<Date> latestDates = new Set<Date>(feederToLatestDate.values());
            
            for (Prediction_Test_SeptOct__dlm rec : [
                SELECT KQ_FEEDER_ID__c,
                       target_high_risk_next_cycle_prediction__c,
                       period_start__c
                FROM Prediction_Test_SeptOct__dlm
                WHERE KQ_FEEDER_ID__c IN :feederIds
                  AND period_start__c IN :latestDates
            ]) {
                Date expectedDate = feederToLatestDate.get(rec.KQ_FEEDER_ID__c);
                
                // Only include records that match the expected latest date
                if (rec.period_start__c == expectedDate) {
                    latestRecordsMap.put(rec.KQ_FEEDER_ID__c, rec);
                }
            }
            
            System.debug(LoggingLevel.DEBUG, String.format(
                '>> Matched {0} records with latest dates.',
                new List<Object>{ latestRecordsMap.size() }
            ));
            
        } catch (QueryException qe) {
            handleException('fetchLatestPredictions', qe);
            throw qe;
        }
        
        return latestRecordsMap;
    }
    
    /**
     * @description Prepares feeder records for upsert operation
     * @param latestRecordsMap Map of feeder ID to prediction record
     * @return List of TGNPDCL_Feeder__c records ready for upsert
     */
    private static List<TGNPDCL_Feeder__c> prepareFeedersForUpsert(
        Map<String, Prediction_Test_SeptOct__dlm> latestRecordsMap
    ) {
        List<TGNPDCL_Feeder__c> feedersToUpsert = new List<TGNPDCL_Feeder__c>();
        
        for (Prediction_Test_SeptOct__dlm rec : latestRecordsMap.values()) {
            feedersToUpsert.add(new TGNPDCL_Feeder__c(
                Feeder_Id__c         = rec.KQ_FEEDER_ID__c,
                Name                 = rec.KQ_FEEDER_ID__c,
                Feeder_Risk_Score__c = rec.target_high_risk_next_cycle_prediction__c,
                Period_Start__c      = rec.period_start__c
            ));
        }
        
        System.debug(LoggingLevel.DEBUG, String.format(
            '>> Prepared {0} records for upsert.',
            new List<Object>{ feedersToUpsert.size() }
        ));
        
        return feedersToUpsert;
    }
    
    /**
     * @description Performs bulk upsert with proper error handling
     * @param feedersToUpsert List of feeder records to upsert
     */
    private static void performBulkUpsert(List<TGNPDCL_Feeder__c> feedersToUpsert) {
        try {
            Database.UpsertResult[] results = Database.upsert(
                feedersToUpsert,
                TGNPDCL_Feeder__c.Feeder_Id__c,
                false // allOrNone = false for partial success
            );
            
            UpsertMetrics metrics = analyzeUpsertResults(results, feedersToUpsert);
            logUpsertMetrics(metrics);
            
        } catch (DmlException dmlEx) {
            handleException('performBulkUpsert', dmlEx);
            throw dmlEx;
        }
    }
    
    /**
     * @description Analyzes upsert results and returns metrics
     * @param results Database.UpsertResult array
     * @param feedersToUpsert List of records that were upserted
     * @return UpsertMetrics object with counts
     */
    private static UpsertMetrics analyzeUpsertResults(
        Database.UpsertResult[] results,
        List<TGNPDCL_Feeder__c> feedersToUpsert
    ) {
        UpsertMetrics metrics = new UpsertMetrics();
        
        for (Integer i = 0; i < results.size(); i++) {
            Database.UpsertResult result = results[i];
            
            if (result.isSuccess()) {
                metrics.successCount++;
                if (result.isCreated()) {
                    metrics.insertCount++;
                } else {
                    metrics.updateCount++;
                }
            } else {
                metrics.errorCount++;
                logUpsertError(result, feedersToUpsert[i]);
            }
        }
        
        return metrics;
    }
    
    /**
     * @description Logs individual upsert errors
     * @param result Database.UpsertResult that failed
     * @param feeder TGNPDCL_Feeder__c record that failed
     */
    private static void logUpsertError(
        Database.UpsertResult result, 
        TGNPDCL_Feeder__c feeder
    ) {
        for (Database.Error err : result.getErrors()) {
            System.debug(LoggingLevel.ERROR, String.format(
                '!! Upsert error for feeder {0}: {1} (Status Code: {2})',
                new List<Object>{
                    feeder.Feeder_Id__c,
                    err.getMessage(),
                    err.getStatusCode()
                }
            ));
        }
    }
    
    /**
     * @description Logs upsert metrics
     * @param metrics UpsertMetrics object
     */
    private static void logUpsertMetrics(UpsertMetrics metrics) {
        System.debug(LoggingLevel.INFO, String.format(
            '>> BATCH COMPLETE: {0} success ({1} inserted, {2} updated), {3} errors.',
            new List<Object>{
                metrics.successCount,
                metrics.insertCount,
                metrics.updateCount,
                metrics.errorCount
            }
        ));
    }
    
    /**
     * @description Inner class to hold upsert metrics
     */
    private class UpsertMetrics {
        public Integer successCount { get; set; }
        public Integer insertCount { get; set; }
        public Integer updateCount { get; set; }
        public Integer errorCount { get; set; }
        
        public UpsertMetrics() {
            this.successCount = 0;
            this.insertCount = 0;
            this.updateCount = 0;
            this.errorCount = 0;
        }
    }
    
    /**
     * @description Centralized exception handling
     * @param context String describing where the exception occurred
     * @param ex Exception that was caught
     */
    private static void handleException(String context, Exception ex) {
        System.debug(LoggingLevel.ERROR, String.format(
            'ERROR in {0}: {1}',
            new List<Object>{ context, ex.getMessage() }
        ));
        System.debug(LoggingLevel.ERROR, String.format(
            'Stack trace: {0}',
            new List<Object>{ ex.getStackTraceString() }
        ));
        System.debug(LoggingLevel.ERROR, String.format(
            'Exception type: {0}',
            new List<Object>{ ex.getTypeName() }
        ));
    }
    
    // ============================================
    // TEST HELPERS
    // ============================================
    
    /**
     * @description Test with small batch - can be called from anonymous apex
     */
    public static void testSmallBatch() {
        System.debug(LoggingLevel.INFO, '=== Testing with small batch (10 feeders) ===');
        
        try {
            Map<String, Date> feederToLatestDate = new Map<String, Date>();
            List<String> testIds = new List<String>();
            
            for (AggregateResult ar : [
                SELECT KQ_FEEDER_ID__c feederId, 
                       MAX(period_start__c) latestDate
                FROM Prediction_Test_SeptOct__dlm
                WHERE KQ_FEEDER_ID__c != null
                GROUP BY KQ_FEEDER_ID__c
                LIMIT 10
            ]) {
                String fid = String.valueOf(ar.get('feederId'));
                Date dt = (Date)ar.get('latestDate');
                
                if (String.isNotBlank(fid) && dt != null) {
                    testIds.add(fid);
                    feederToLatestDate.put(fid, dt);
                }
            }
            
            if (testIds.isEmpty()) {
                System.debug(LoggingLevel.WARN, 'No test data found.');
                return;
            }
            
            System.debug(LoggingLevel.INFO, String.format(
                'Testing with {0} feeders.',
                new List<Object>{ testIds.size() }
            ));
            
            fetchAndUpsertInternal(testIds, feederToLatestDate);
            System.debug(LoggingLevel.INFO, '=== Test complete ===');
            
        } catch (Exception e) {
            handleException('testSmallBatch', e);
        }
    }
}