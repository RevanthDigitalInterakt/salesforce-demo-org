public with sharing class TouristFeedbackResponse {
    @InvocableVariable(label='Location')
    public String location;

    @InvocableVariable(label='Positive Feedback Count')
    public Integer positive;

    @InvocableVariable(label='Negative Feedback Count')
    public Integer negative;

    @InvocableVariable(label='Neutral Feedback Count')
    public Integer neutral;

    @InvocableVariable(label='Top Comments')
    public List<String> topComments;

    @InvocableVariable(label='Recommended Actions')
    public List<String> actions;
}