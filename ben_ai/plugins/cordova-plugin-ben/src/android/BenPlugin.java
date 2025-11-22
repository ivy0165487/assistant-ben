package org.assistant.ben.plugin;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.pm.PackageManager;
import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.os.Environment;
import android.util.Base64;
import android.os.Bundle;
import android.content.Intent;

import org.apache.cordova.PluginResult;

import org.apache.cordova.CallbackContext;
import org.apache.cordova.CordovaPlugin;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import android.speech.RecognitionListener;
import android.speech.RecognizerIntent;
import android.speech.SpeechRecognizer;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.util.ArrayList;

public class BenPlugin extends CordovaPlugin {
    private CallbackContext callback = null;
    private SpeechRecognizer sr = null;
    private boolean running = false;

    @Override
    public boolean execute(String action, JSONArray args, CallbackContext callbackContext) throws JSONException {
        if(action.equals("startListening")){
            this.callback = callbackContext;
            cordova.getActivity().runOnUiThread(new Runnable(){ public void run(){ startRecognizer(); } });
            // keep callback
            return true;
        } else if(action.equals("stopListening")){
            stopRecognizer();
            callbackContext.success();
            return true;
        }
        return false;
    }

    private void startRecognizer(){
        if(running) return;
        Activity act = cordova.getActivity();
        if(!SpeechRecognizer.isRecognitionAvailable(act)){
            sendError("SpeechRecognizer not available");
            return;
        }
        sr = SpeechRecognizer.createSpeechRecognizer(act);
        IntentListener listener = new IntentListener();
        sr.setRecognitionListener(listener);

        startRecognitionLoop();
    }

    private void startRecognitionLoop(){
        Activity act = cordova.getActivity();
        try{
            Intent intent = new RecognizerIntentCompat().getIntent();
            sr.startListening(intent);
            running = true;
        }catch(Exception e){ sendError(e.getMessage()); }
    }

    private void restartRecognizer(){
        try{ if(sr!=null){ sr.cancel(); sr.stopListening(); } }catch(Exception e){}
        // small delay
        cordova.getThreadPool().execute(new Runnable(){ public void run(){ try{ Thread.sleep(300); } catch(Exception e){} startRecognitionLoop(); } });
    }

    private void stopRecognizer(){
        running = false;
        try{ if(sr!=null){ sr.destroy(); sr = null; } }catch(Exception e){}
    }

    private void sendError(String msg){
        if(callback!=null) callback.error(msg);
    }

    private void sendEvent(JSONObject o){
        if(callback!=null){
            PluginResult pr = new PluginResult(PluginResult.Status.OK, o);
            pr.setKeepCallback(true);
            callback.sendPluginResult(pr);
        }
    }

    private class IntentListener implements RecognitionListener {
        @Override public void onReadyForSpeech(Bundle params) {}
        @Override public void onBeginningOfSpeech() {}
        @Override public void onRmsChanged(float rmsdB) {}
        @Override public void onBufferReceived(byte[] buffer) {}
        @Override public void onEndOfSpeech() {}
        @Override public void onError(int error){
            // restart listening
            if(running) restartRecognizer();
        }
        @Override public void onResults(Bundle results){
            processResults(results);
            if(running) restartRecognizer();
        }
        @Override public void onPartialResults(Bundle partialResults){
            processResults(partialResults);
        }
        @Override public void onEvent(int eventType, Bundle params) {}

        private void processResults(Bundle results){
            if(results==null) return;
            ArrayList<String> texts = results.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
            if(texts==null || texts.size()==0) return;
            String t = texts.get(0).toLowerCase();
            try{
                JSONObject ev = new JSONObject();
                ev.put("event","transcript");
                ev.put("transcript", t);
                sendEvent(ev);
            }catch(Exception e){}

            // Detect word 'ben' in Latin or Cyrillic 'бен'
            if(t.matches(".*\\bben\\b.*") || t.matches(".*\\bбен\\b.*")){
                // Wake detected — record 6s and return base64 WAV
                cordova.getThreadPool().execute(new Runnable(){ public void run(){ try{ byte[] wav = recordSixSeconds(); if(wav!=null){ try{ JSONObject ev = new JSONObject(); ev.put("event","recording"); ev.put("mime","audio/wav"); ev.put("base64", Base64.encodeToString(wav, Base64.NO_WRAP)); ev.put("transcript", t); sendEvent(ev); }catch(Exception e){} } }catch(Exception e){ sendError(e.getMessage()); } } });
            }
        }
    }

    private byte[] recordSixSeconds() throws IOException {
        int sampleRate = 16000;
        int channelConfig = AudioFormat.CHANNEL_IN_MONO;
        int audioFormat = AudioFormat.ENCODING_PCM_16BIT;
        int minBuf = AudioRecord.getMinBufferSize(sampleRate, channelConfig, audioFormat);
        AudioRecord ar = new AudioRecord(MediaRecorder.AudioSource.MIC, sampleRate, channelConfig, audioFormat, Math.max(minBuf, sampleRate * 2));
        int seconds = 6;
        int totalSamples = sampleRate * seconds;
        ByteArrayOutputStream baos = new ByteArrayOutputStream();
        short[] buffer = new short[1024];
        ar.startRecording();
        int samplesRead = 0;
        while(samplesRead < totalSamples){
            int toRead = Math.min(buffer.length, totalSamples - samplesRead);
            int r = ar.read(buffer, 0, toRead);
            if(r > 0){
                for(int i=0;i<r;i++){ baos.write((byte)(buffer[i] & 0xff)); baos.write((byte)((buffer[i] >> 8) & 0xff)); }
                samplesRead += r;
            } else {
                break;
            }
        }
        ar.stop();
        ar.release();

        byte[] pcm = baos.toByteArray();
        return wavFromPcm(pcm, sampleRate, 1, 16);
    }

    private byte[] wavFromPcm(byte[] pcm, int sampleRate, int channels, int bitsPerSample) throws IOException{
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        int byteRate = sampleRate * channels * bitsPerSample / 8;
        // RIFF header
        out.write(new byte[]{'R','I','F','F'});
        int dataLen = pcm.length + 36;
        out.write(intToByteArrayLE(dataLen));
        out.write(new byte[]{'W','A','V','E'});
        out.write(new byte[]{'f','m','t',' '});
        out.write(intToByteArrayLE(16)); // subchunk1 size
        out.write(shortToByteArrayLE((short)1)); // PCM
        out.write(shortToByteArrayLE((short)channels));
        out.write(intToByteArrayLE(sampleRate));
        out.write(intToByteArrayLE(byteRate));
        out.write(shortToByteArrayLE((short)(channels * bitsPerSample / 8)));
        out.write(shortToByteArrayLE((short)bitsPerSample));
        out.write(new byte[]{'d','a','t','a'});
        out.write(intToByteArrayLE(pcm.length));
        out.write(pcm);
        return out.toByteArray();
    }

    private byte[] intToByteArrayLE(int i){
        return new byte[]{(byte)(i&0xff),(byte)((i>>8)&0xff),(byte)((i>>16)&0xff),(byte)((i>>24)&0xff)};
    }
    private byte[] shortToByteArrayLE(short s){
        return new byte[]{(byte)(s&0xff),(byte)((s>>8)&0xff)};
    }

    // Small helper to build RecognizerIntent with free-form
    private static class RecognizerIntentCompat {
        public android.content.Intent getIntent(){
            android.content.Intent intent = new RecognizerIntent();
            intent.setAction(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
            intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
            intent.putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true);
            intent.putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3);
            return intent;
        }
    }
}
