import { LightningElement, api, track } from 'lwc';
import { subscribe, unsubscribe, onError } from 'lightning/empApi';

export default class AudioPlayer extends LightningElement {
    @api recordId;
    @track hasAudio = false;
    @track isPlaying = false;
    @track isLoading = false;
    @track errorMessage = '';
    @track progress = 0;
    @track currentTime = 0;
    @track duration = 0;
    @track languageLabel = 'English';
    
    audioElement = null;
    audioBase64 = null;
    subscription = {};
    channelName = '/event/TTS_Audio_Event__e';
    progressInterval = null;

    // Language code to label mapping
    languageMap = {
        'en': 'English',
        'hi': 'Hindi',
        'te': 'Telugu',
        'ta': 'Tamil',
        'kn': 'Kannada',
        'ml': 'Malayalam',
        'bn': 'Bengali',
        'gu': 'Gujarati',
        'mr': 'Marathi',
        'pa': 'Punjabi',
        'or': 'Odia'
    };

    connectedCallback() {
        this.registerErrorListener();
        this.handleSubscribe();
    }

    disconnectedCallback() {
        this.handleUnsubscribe();
        this.cleanup();
    }

    // Subscribe to Platform Event
    handleSubscribe() {
        const messageCallback = (response) => {
            console.log('New TTS Audio Event received: ', JSON.stringify(response));
            
            const audioBase64 = response.data.payload.Audio_Base64__c;
            const languageCode = response.data.payload.Language_Code__c || 'en';
            
            if (audioBase64) {
                this.loadAudio(audioBase64, languageCode);
            }
        };

        subscribe(this.channelName, -1, messageCallback).then(response => {
            console.log('Successfully subscribed to : ', JSON.stringify(response.channel));
            this.subscription = response;
        });
    }

    handleUnsubscribe() {
        unsubscribe(this.subscription, response => {
            console.log('Unsubscribed: ', JSON.stringify(response));
        });
    }

    registerErrorListener() {
        onError(error => {
            console.log('EMP API error: ', JSON.stringify(error));
            this.errorMessage = 'Connection error. Please refresh.';
        });
    }

    // Load audio from base64
    loadAudio(base64Audio, languageCode) {
        try {
            this.isLoading = true;
            this.errorMessage = '';
            this.audioBase64 = base64Audio;
            
            // Set language label
            this.languageLabel = this.languageMap[languageCode] || 'Audio';
            
            // Convert base64 to blob
            const audioBlob = this.base64ToBlob(base64Audio, 'audio/wav');
            const audioUrl = URL.createObjectURL(audioBlob);
            
            // Cleanup previous audio
            this.cleanup();
            
            // Create new audio element
            this.audioElement = new Audio(audioUrl);
            
            // Setup event listeners
            this.audioElement.addEventListener('loadedmetadata', () => {
                this.duration = this.audioElement.duration;
                this.hasAudio = true;
                this.isLoading = false;
                console.log('Audio loaded, duration:', this.duration);
            });
            
            this.audioElement.addEventListener('ended', () => {
                this.handleAudioEnded();
            });
            
            this.audioElement.addEventListener('error', (e) => {
                console.error('Audio error:', e);
                this.errorMessage = 'Failed to load audio';
                this.isLoading = false;
                this.hasAudio = false;
            });
            
        } catch (error) {
            console.error('Error loading audio:', error);
            this.errorMessage = 'Error processing audio';
            this.isLoading = false;
            this.hasAudio = false;
        }
    }

    // Play button clicked
    handlePlay() {
        if (this.audioElement) {
            this.audioElement.play()
                .then(() => {
                    this.isPlaying = true;
                    this.startProgressTracking();
                })
                .catch(error => {
                    console.error('Error playing audio:', error);
                    this.errorMessage = 'Failed to play audio';
                });
        }
    }

    // Pause button clicked
    handlePause() {
        if (this.audioElement) {
            this.audioElement.pause();
            this.isPlaying = false;
            this.stopProgressTracking();
        }
    }

    // Volume toggle
    handleVolumeToggle() {
        if (this.audioElement) {
            this.audioElement.muted = !this.audioElement.muted;
        }
    }

    // Track playback progress
    startProgressTracking() {
        this.progressInterval = setInterval(() => {
            if (this.audioElement && this.isPlaying) {
                this.currentTime = this.audioElement.currentTime;
                this.progress = (this.currentTime / this.duration) * 100;
            }
        }, 100);
    }

    stopProgressTracking() {
        if (this.progressInterval) {
            clearInterval(this.progressInterval);
            this.progressInterval = null;
        }
    }

    // Audio finished playing
    handleAudioEnded() {
        this.isPlaying = false;
        this.progress = 0;
        this.currentTime = 0;
        this.stopProgressTracking();
        
        // Reset to beginning
        if (this.audioElement) {
            this.audioElement.currentTime = 0;
        }
    }

    // Cleanup audio resources
    cleanup() {
        this.stopProgressTracking();
        
        if (this.audioElement) {
            this.audioElement.pause();
            this.audioElement.src = '';
            this.audioElement = null;
        }
        
        this.isPlaying = false;
        this.progress = 0;
        this.currentTime = 0;
    }

    // Convert base64 to Blob
    base64ToBlob(base64, mimeType) {
        const byteCharacters = atob(base64);
        const byteNumbers = new Array(byteCharacters.length);
        
        for (let i = 0; i < byteCharacters.length; i++) {
            byteNumbers[i] = byteCharacters.charCodeAt(i);
        }
        
        const byteArray = new Uint8Array(byteNumbers);
        return new Blob([byteArray], { type: mimeType });
    }

    // Computed properties for display
    get currentTimeDisplay() {
        return this.formatTime(this.currentTime);
    }

    get durationDisplay() {
        return this.formatTime(this.duration);
    }

    get progressVariant() {
        return this.isPlaying ? 'base' : 'base';
    }

    // Format seconds to MM:SS
    formatTime(seconds) {
        if (!seconds || isNaN(seconds)) return '0:00';
        
        const mins = Math.floor(seconds / 60);
        const secs = Math.floor(seconds % 60);
        return `${mins}:${secs.toString().padStart(2, '0')}`;
    }

    // Public API method to load audio programmatically
    @api
    playBase64Audio(base64Audio, languageCode = 'en') {
        this.loadAudio(base64Audio, languageCode);
    }
}