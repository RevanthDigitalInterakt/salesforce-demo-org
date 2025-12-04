public class BhashiniTTSService {
    
    // Invocable method for Agentforce
    @InvocableMethod(label='Generate Speech from Text' description='Converts text to speech using Bhashini TTS API')
    public static List<TTSResponse> generateSpeech(List<TTSRequest> requests) {
        List<TTSResponse> responses = new List<TTSResponse>();
        
        for(TTSRequest req : requests) {
            TTSResponse response = new TTSResponse();
            try {
                String audioBase64 = callBhashiniTTS(
                    req.text, 
                    req.language != null ? req.language : 'en',
                    req.gender != null ? req.gender : 'female'
                );
                
                // Publish Platform Event for real-time audio delivery
                if(String.isNotBlank(req.sessionId)) {
                    publishAudioEvent(audioBase64, req.sessionId, req.language != null ? req.language : 'en');
                }
                
                response.audioBase64 = audioBase64;
                response.success = true;
                response.message = 'Audio generated successfully';
            } catch(Exception e) {
                response.success = false;
                response.message = 'Error: ' + e.getMessage();
                response.audioBase64 = '';
                System.debug('TTS Error: ' + e.getMessage());
            }
            responses.add(response);
        }
        
        return responses;
    }
    
    // Main method to call Bhashini TTS API - matches your cURL exactly
    private static String callBhashiniTTS(String text, String language, String gender) {
        
        // Get Bhashini credentials
        String apiKey = getBhashiniAPIKey();
        String endpoint = 'https://dhruva-api.bhashini.gov.in/services/inference/pipeline';
        
        // Get correct serviceId based on language
        String serviceId = getServiceId(language);
        
        // Construct request body exactly as your cURL
        Map<String, Object> requestBody = new Map<String, Object>{
            'pipelineTasks' => new List<Object>{
                new Map<String, Object>{
                    'taskType' => 'tts',
                    'config' => new Map<String, Object>{
                        'language' => new Map<String, Object>{
                            'sourceLanguage' => language
                        },
                        'serviceId' => serviceId,
                        'gender' => gender,
                        'samplingRate' => 8000
                    }
                }
            },
            'inputData' => new Map<String, Object>{
                'input' => new List<Object>{
                    new Map<String, Object>{
                        'source' => text
                    }
                }
            }
        };
        
        // Make HTTP callout
        HttpRequest httpReq = new HttpRequest();
        httpReq.setEndpoint(endpoint);
        httpReq.setMethod('POST');
        httpReq.setHeader('Accept', '*/*');
        httpReq.setHeader('Authorization', apiKey);
        httpReq.setHeader('Content-Type', 'application/json');
        httpReq.setTimeout(120000); // 2 minutes timeout
        httpReq.setBody(JSON.serialize(requestBody));
        
        System.debug('Request Body: ' + JSON.serialize(requestBody));
        
        Http http = new Http();
        HttpResponse httpRes = http.send(httpReq);
        
        System.debug('Response Status: ' + httpRes.getStatusCode());
        System.debug('Response Body: ' + httpRes.getBody());
        
        if(httpRes.getStatusCode() == 200) {
            Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(httpRes.getBody());
            
            // Extract base64 audio from response
            // Response structure: { "pipelineResponse": [ { "audio": [ { "audioContent": "base64..." } ] } ] }
            List<Object> pipelineResponse = (List<Object>) responseMap.get('pipelineResponse');
            
            if(pipelineResponse != null && pipelineResponse.size() > 0) {
                Map<String, Object> firstResponse = (Map<String, Object>) pipelineResponse[0];
                List<Object> audioList = (List<Object>) firstResponse.get('audio');
                
                if(audioList != null && audioList.size() > 0) {
                    Map<String, Object> audioData = (Map<String, Object>) audioList[0];
                    String audioContent = (String) audioData.get('audioContent');
                    
                    return audioContent;
                } else {
                    throw new CalloutException('No audio content in response');
                }
            } else {
                throw new CalloutException('Invalid response structure from Bhashini API');
            }
        } else {
            throw new CalloutException('Bhashini API Error: ' + httpRes.getStatusCode() + ' - ' + httpRes.getBody());
        }
    }
    
    // Get API Key from Custom Metadata
    private static String getBhashiniAPIKey() {
        // Option 1: From Custom Metadata (Recommended)
        List<Bhashini_Config__mdt> configs = [
            SELECT API_Key__c 
            FROM Bhashini_Config__mdt 
            WHERE DeveloperName = 'Default' 
            LIMIT 1
        ];
        
        if(!configs.isEmpty() && String.isNotBlank(configs[0].API_Key__c)) {
            return configs[0].API_Key__c;
        }
        
        // Option 2: Hardcoded (Not recommended for production)
        // Replace with your actual key
        return 'your-api-key-here';
    }
    
    // Map language codes to Bhashini service IDs
    private static String getServiceId(String language) {
        // Service IDs based on language families
        Map<String, String> serviceMap = new Map<String, String>{
            // Dravidian languages
            'te' => 'ai4bharat/indic-tts-coqui-dravidian-gpu--t4',
            'ta' => 'ai4bharat/indic-tts-coqui-dravidian-gpu--t4',
            'kn' => 'ai4bharat/indic-tts-coqui-dravidian-gpu--t4',
            'ml' => 'ai4bharat/indic-tts-coqui-dravidian-gpu--t4',
            
            // Indo-Aryan languages
            'hi' => 'ai4bharat/indic-tts-coqui-indo_aryan-gpu--t4',
            'bn' => 'ai4bharat/indic-tts-coqui-indo_aryan-gpu--t4',
            'gu' => 'ai4bharat/indic-tts-coqui-indo_aryan-gpu--t4',
            'mr' => 'ai4bharat/indic-tts-coqui-indo_aryan-gpu--t4',
            'pa' => 'ai4bharat/indic-tts-coqui-indo_aryan-gpu--t4',
            'or' => 'ai4bharat/indic-tts-coqui-indo_aryan-gpu--t4',
            
            // English and others
            'en' => 'ai4bharat/indic-tts-coqui-misc-gpu--t4'
        };
        
        String serviceId = serviceMap.get(language.toLowerCase());
        
        // Default to dravidian if language not found (as per your cURL)
        return serviceId != null ? serviceId : 'ai4bharat/indic-tts-coqui-dravidian-gpu--t4';
    }
    
    // Publish Platform Event for audio delivery to LWC
    private static void publishAudioEvent(String audioBase64, String sessionId, String language) {
        // Check if Platform Event exists
        try {
            TTS_Audio_Event__e audioEvent = new TTS_Audio_Event__e(
                Audio_Base64__c = audioBase64,
                Session_Id__c = sessionId
            );
            
            Database.SaveResult sr = EventBus.publish(audioEvent);
            
            if(sr.isSuccess()) {
                System.debug('Platform Event published successfully');
            } else {
                System.debug('Event publish failed: ' + sr.getErrors());
            }
        } catch(Exception e) {
            System.debug('Platform Event error: ' + e.getMessage());
        }
    }
    
    // Request wrapper class
    public class TTSRequest {
        @InvocableVariable(required=true label='Text to Convert' description='The text that needs to be converted to speech')
        public String text;
        
        @InvocableVariable(required=false label='Language Code' description='Language code: en, hi, te, ta, etc.')
        public String language;
        
        @InvocableVariable(required=false label='Voice Gender' description='Voice gender: male or female')
        public String gender;
        
        @InvocableVariable(required=false label='Session ID' description='Unique session identifier for the chat')
        public String sessionId;
    }
    
    // Response wrapper class
    public class TTSResponse {
        @InvocableVariable(label='Audio Base64' description='Base64 encoded audio content')
        public String audioBase64;
        
        @InvocableVariable(label='Success' description='Whether the operation was successful')
        public Boolean success;
        
        @InvocableVariable(label='Message' description='Status or error message')
        public String message;
    }
}