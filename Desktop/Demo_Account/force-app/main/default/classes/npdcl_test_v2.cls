public with sharing class npdcl_test_v2 {

    // Output structure for Flow (only Feeder ID now)
    public class FeederOutput {
        @InvocableVariable(label='Feeder ID') 
        public String feederId;
    }

    // Input structure for Flow
    public class FeederInput {
        @InvocableVariable(label='Feeder ID List') 
        public List<String> feederIds;
    }

    @InvocableMethod(label='Get Feeders'
                     description='Fetches feeder IDs from feeder_monthly_max_1__dlm for given feederIds')
    public static List<FeederOutput> getFeeders(List<FeederInput> inputs) {
        // Collect all feeder IDs passed from Flow
        Set<String> allFeederIds = new Set<String>();
        for (FeederInput input : inputs) {
            if (input.feederIds != null) {
                allFeederIds.addAll(input.feederIds);
            }
        }
        if (allFeederIds.isEmpty()) {
            return new List<FeederOutput>();
        }

        // Query feeder IDs
        List<feeder_monthly_max_1__dlm> feeders = [
            SELECT KQ_FEEDER_ID1__c
            FROM feeder_monthly_max_1__dlm
            WHERE KQ_FEEDER_ID1__c IN :allFeederIds
        ];

        // Prepare output for Flow
        List<FeederOutput> outputs = new List<FeederOutput>();
        for (feeder_monthly_max_1__dlm f : feeders) {
            FeederOutput fo = new FeederOutput();
            fo.feederId = f.KQ_FEEDER_ID1__c;
            outputs.add(fo);
        }
        return outputs;
    }
}