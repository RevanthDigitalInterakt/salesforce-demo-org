public with sharing class TouristFeedbackAgent {

    public class Input {
        @InvocableVariable(label = 'Location')
        public String location;

        @InvocableVariable(label = 'Start Date')
        public Date startDate;

        @InvocableVariable(label = 'End Date')
        public Date endDate;
    }

    @InvocableMethod(label = 'Tourist Feedback Summary')
    public static List<TouristFeedbackResponse> summarize(List<Input> inputList) {
        List<TouristFeedbackResponse> results = new List<TouristFeedbackResponse>();

        if (inputList == null || inputList.isEmpty() || !hasAccessToFields()) {
            return results;
        }

        Input input = inputList[0];
        List<Tourist_Feedback__c> feedbacks = fetchFeedback(input);

        results.add(processFeedback(input.location, feedbacks));
        return results;
    }

    private static Boolean hasAccessToFields() {
        return Schema.sObjectType.Tourist_Feedback__c.isAccessible()
            && Schema.sObjectType.Tourist_Feedback__c.fields.Feedback_Sentiment__c.isAccessible()
            && Schema.sObjectType.Tourist_Feedback__c.fields.Feedback_Text__c.isAccessible()
            && Schema.sObjectType.Tourist_Feedback__c.fields.Recommended_Action__c.isAccessible()
            && Schema.sObjectType.Tourist_Feedback__c.fields.Location__c.isAccessible()
            && Schema.sObjectType.Tourist_Feedback__c.fields.Feedback_Date__c.isAccessible();
    }

    private static List<Tourist_Feedback__c> fetchFeedback(Input input) {
        if (!Schema.sObjectType.Tourist_Feedback__c.isAccessible()) {
            return new List<Tourist_Feedback__c>();
        }

        return [
            SELECT Feedback_Sentiment__c, Feedback_Text__c, Recommended_Action__c
            FROM Tourist_Feedback__c
            WHERE Location__c = :input.location
                AND Feedback_Date__c >= :input.startDate
                AND Feedback_Date__c <= :input.endDate
        ];
    }

    private static TouristFeedbackResponse processFeedback(String location, List<Tourist_Feedback__c> feedbacks) {
        Integer pos = 0;
        Integer neg = 0;
        Integer neu = 0;

        List<String> comments = new List<String>();
        Set<String> actions = new Set<String>();

        for (Tourist_Feedback__c fb : feedbacks) {
            String sentiment = fb.Feedback_Sentiment__c;

            if (sentiment == 'Positive') {
                pos++;
            } else if (sentiment == 'Negative') {
                neg++;
            } else {
                neu++;
            }

            if (comments.size() < 3 && String.isNotBlank(fb.Feedback_Text__c)) {
                comments.add(fb.Feedback_Text__c);
            }

            if (String.isNotBlank(fb.Recommended_Action__c)) {
                actions.add(fb.Recommended_Action__c);
            }
        }

        TouristFeedbackResponse summary = new TouristFeedbackResponse();
        summary.location = location;
        summary.positive = pos;
        summary.negative = neg;
        summary.neutral = neu;
        summary.topComments = comments;
        summary.actions = new List<String>(actions);

        return summary;
    }
}