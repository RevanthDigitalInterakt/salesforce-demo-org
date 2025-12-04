public with sharing class FeederForecastProcessor {

    @InvocableMethod(label='Process Latest Feeder Forecasts'
                     description='Queries the latest forecast data for each feeder and queues an update job.')
    public static void processFeederData(List<String> dummyInput) {
        // 1. Aggregate query to get latest period per feeder
        List<AggregateResult> latestPeriods = [
            SELECT FEEDER_ID__c feederId, MAX(PERIOD_START__c) latestPeriod
            FROM forecast_feeder_weather_15day_FW_Mod__dlm
            GROUP BY FEEDER_ID__c
        ];
        if (latestPeriods.isEmpty()) return;

        // 2. Build map of feederId -> Date
        Map<String, Date> feederToPeriodMap = new Map<String, Date>();
        for (AggregateResult ar : latestPeriods) {
            String feederId = (String) ar.get('feederId');
            Object periodValue = ar.get('latestPeriod');
            if (feederId != null && periodValue != null) {
                feederToPeriodMap.put(feederId, ((DateTime) periodValue).date());
            }
        }
        if (feederToPeriodMap.isEmpty()) return;

        // 3. Queue the async job
        System.enqueueJob(new FeederUpdateJob(feederToPeriodMap));
    }
}