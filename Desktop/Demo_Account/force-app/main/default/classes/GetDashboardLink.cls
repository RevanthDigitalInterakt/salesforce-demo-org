public class GetDashboardLink {
    
    public class Request {
        @InvocableVariable(required=true)
        public String input; 
    }

    public class Response {
        @InvocableVariable
        public String dashboardUrl;
    }

    @InvocableMethod(label='Get Tableau Dashboard URL' description='Returns the URL for the Tableau dashboard')
    public static List<Response> getDashboardUrl(List<Request> requests) {
        List<Response> responses = new List<Response>();

        for (Request req : requests) {
            Response res = new Response();
            res.dashboardUrl = 'https://gr1750061834112.lightning.force.com/tableau/workspace/Revanth_Dashboard';
            responses.add(res);
        }

        return responses;
    }
}