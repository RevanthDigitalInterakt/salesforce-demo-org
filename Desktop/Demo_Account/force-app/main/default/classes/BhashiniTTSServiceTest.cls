@isTest
public class BhashiniTTSServiceTest {
    
    @isTest
    static void testGenerateSpeechSuccess() {
        // Mock successful API response
        Test.setMock(HttpCalloutMock.class, new BhashiniTTSMock(true));
        
        // Create test request
        BhashiniTTSService.TTSRequest request = new BhashiniTTSService.TTSRequest();
        request.text = 'Hello, this is a test message';
        request.language = 'en';
        request.gender = 'female';
        request.sessionId = 'test-session-123';
        
        List<BhashiniTTSService.TTSRequest> requests = new List<BhashiniTTSService.TTSRequest>{request};
        
        Test.startTest();
        List<BhashiniTTSService.TTSResponse> responses = BhashiniTTSService.generateSpeech(requests);
        Test.stopTest();
        
        // Assert
        System.assertEquals(1, responses.size());
        System.assertEquals(true, responses[0].success);
        System.assertNotEquals(null, responses[0].audioBase64);
    }
    
    @isTest
    static void testGenerateSpeechError() {
        // Mock error response
        Test.setMock(HttpCalloutMock.class, new BhashiniTTSMock(false));
        
        // Create test request
        BhashiniTTSService.TTSRequest request = new BhashiniTTSService.TTSRequest();
        request.text = 'Hello';
        request.language = 'en';
        
        List<BhashiniTTSService.TTSRequest> requests = new List<BhashiniTTSService.TTSRequest>{request};
        
        Test.startTest();
        List<BhashiniTTSService.TTSResponse> responses = BhashiniTTSService.generateSpeech(requests);
        Test.stopTest();
        
        // Assert
        System.assertEquals(1, responses.size());
        System.assertEquals(false, responses[0].success);
    }
    
    // Mock HTTP Callout
    public class BhashiniTTSMock implements HttpCalloutMock {
        private Boolean isSuccess;
        
        public BhashiniTTSMock(Boolean isSuccess) {
            this.isSuccess = isSuccess;
        }
        
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            
            if(isSuccess) {
                res.setStatusCode(200);
                // Mock successful response with base64 audio
                String responseBody = '{' +
                    '"pipelineResponse": [' +
                        '{' +
                            '"audio": [' +
                                '{' +
                                    '"audioContent": "UklGRiQAAABXQVZFZm10IBAAAAABAAEAQB8AAEAfAAABAAgAZGF0YQAAAAA="' +
                                '}' +
                            ']' +
                        '}' +
                    ']' +
                '}';
                res.setBody(responseBody);
            } else {
                res.setStatusCode(500);
                res.setBody('{"error": "Internal Server Error"}');
            }
            
            return res;
        }
    }
}