public with sharing class npdcl_test {
    
    // Output structure for Flow
    public class FeederOutput {
        @InvocableVariable(label='Feeder ID') public String feederId;
        @InvocableVariable(label='Location') public String internalOrg;
        @InvocableVariable(label='Risk Score') public Decimal riskScore;
        @InvocableVariable(label='Period End') public DateTime periodEnd;
    }

    // Input structure for Flow
    public class FeederInput {
        @InvocableVariable(label='Feeder ID List') public List<String> feederIds;
    }

    /**
     * Bulkified Invocable Method to fetch the latest high-risk feeders.
     * Accepts multiple feeder ID lists (one per Flow invocation) and processes all at once.
     */
    @InvocableMethod(label='Get Latest High-Risk Feeders'
                     description='Returns latest records for feeders with risk > 60% based on period_end__c')
    public static List<FeederOutput> getLatestHighRiskFeeders(List<FeederInput> inputs) {
        // Combine all feeder IDs from multiple Flow inputs into one Set for bulkification
        Set<String> allFeederIds = new Set<String>();
        for (FeederInput input : inputs) {
            if (input.feederIds != null) {
                allFeederIds.addAll(input.feederIds);
            }
        }
        if (allFeederIds.isEmpty()) {
            return new List<FeederOutput>();
        }

        // STEP 1: Aggregate query to get the latest period_end__c for each feeder
        List<AggregateResult> latestAgg = [
            SELECT KQ_FEEDER_ID1__c feederId, MAX(period_end__c) latestDate
            FROM feeder_monthly_max_1__dlm
            WHERE target_high_risk_next_cycle_prediction__c > 60
            AND KQ_FEEDER_ID1__c IN :allFeederIds
            GROUP BY KQ_FEEDER_ID1__c
        ];

        Map<String, DateTime> latestMap = new Map<String, DateTime>();
        for (AggregateResult ar : latestAgg) {
            latestMap.put((String)ar.get('feederId'), (DateTime)ar.get('latestDate'));
        }
        if (latestMap.isEmpty()) {
            return new List<FeederOutput>();
        }

        // STEP 2: Fetch the full records for the latest feeders
        List<feeder_monthly_max_1__dlm> feeders = [
            SELECT Id,
                   KQ_FEEDER_ID1__c,
                   InternalOrganization__c,
                   target_high_risk_next_cycle_prediction__c,
                   period_end__c
            FROM feeder_monthly_max_1__dlm
            WHERE KQ_FEEDER_ID1__c IN :latestMap.keySet()
              AND period_end__c IN :latestMap.values()
            ORDER BY KQ_FEEDER_ID1__c
        ];

        // STEP 3: Map to Flow output
        List<FeederOutput> outputs = new List<FeederOutput>();
        for (feeder_monthly_max_1__dlm f : feeders) {
            FeederOutput fo = new FeederOutput();
            fo.feederId  = f.KQ_FEEDER_ID1__c;
            fo.internalOrg = f.InternalOrganization__c;
            fo.riskScore = f.target_high_risk_next_cycle_prediction__c;
            fo.periodEnd = f.period_end__c;
            outputs.add(fo);
        }
        return outputs;
    }
}