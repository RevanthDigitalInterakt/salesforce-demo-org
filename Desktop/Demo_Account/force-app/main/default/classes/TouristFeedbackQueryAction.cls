public with sharing class TouristFeedbackQueryAction {

    // Input from Agent
    public class Input {
        @InvocableVariable(required=true)
        public String location;
    }

    // Output to Agent
    public class Output {
        @InvocableVariable public String Location;
        @InvocableVariable public String PlaceVisited;
        @InvocableVariable public String FeedbackSentiment;
        @InvocableVariable public String RecommendedAction;
    }

    @InvocableMethod(label='Query Tourist Feedbacks' description='Fetch location sentiment and recommended action based on feedback.')
    public static List<Output> execute(List<Input> requests) {

        List<Output> results = new List<Output>();

        if(requests == null || requests.isEmpty() || String.isBlank(requests[0].location)) {
            throw new IllegalArgumentException('Location is required.');
        }

        String locationFilter = String.escapeSingleQuotes(requests[0].location);

        // Query matching feedbacks
        List<Tourist_Feedback__c> feedbacks = [
            SELECT Location__c, Placed_visited__c, Feedback_Sentiment__c, Recommended_Action__c
            FROM Tourist_Feedback__c
            WHERE Location__c = :locationFilter
            ORDER BY Feedback_Date__c DESC
            LIMIT 10
        ];

        if(feedbacks.isEmpty()) {
            // Return a fallback output so Agent doesn’t fail
            Output o = new Output();
            o.Location = requests[0].location;
            o.PlaceVisited = 'No records found';
            o.FeedbackSentiment = 'No records found';
            o.RecommendedAction = 'No records found';
            results.add(o);
        } else {
            for(Tourist_Feedback__c fb : feedbacks) {
                Output o = new Output();
                o.Location = fb.Location__c;
                o.PlaceVisited = fb.Placed_visited__c;
                o.FeedbackSentiment = fb.Feedback_Sentiment__c;
                o.RecommendedAction = fb.Recommended_Action__c;
                results.add(o);
            }
        }

        return results;
    }
}