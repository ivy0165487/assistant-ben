# Assistant Ben — Build & Install

This project contains a minimal Cordova app `Assistant Ben`.


This repository includes a convenience PowerShell script `build_apk.ps1` that automates building a release APK, zipaligning, signing, and optional installation.

NOTE: To keep the repo small for GitHub upload I removed heavy build artifacts from the workspace (`node_modules/`, `platforms/`, `package-lock.json`). This means after you clone or download the repo, run `npm install` and Cordova will re-create the platform locally when building.

Prerequisites
- Node.js + npm (to run `npm install` locally if needed)
- Java JDK 11+ (set `JAVA_HOME`)
- Android SDK (for local builds only)

Quick steps (PowerShell, from project root):

```powershell
# make script executable if needed then run it
.\build_apk.ps1
```

The script will:
- install npm deps (if necessary)
- ensure Cordova is installed
- add `android@10.1.2` platform and build the release APK
- zipalign and sign the APK (creates a default keystore if none exists)

Diagnostics
- A diagnostic page `www/diagnose.html` is included. Build and install the debug APK and open the app, or temporarily set the `content` in `config.xml` to `diagnose.html` to test the WebView directly. The page reports availability of `getUserMedia`, `MediaRecorder`, `SpeechRecognition` and shows the navigator userAgent.

Commands to run locally to check your environment (PowerShell):

```powershell
# Environment variables
echo "ANDROID_SDK_ROOT=$env:ANDROID_SDK_ROOT"
echo "ANDROID_HOME=$env:ANDROID_HOME"
echo "JAVA_HOME=$env:JAVA_HOME"

# Java
java -version

# Cordova & Node
cordova -v
node -v
npm -v

# SDK tools and installed platforms
Get-ChildItem "$env:ANDROID_SDK_ROOT\build-tools" -Directory | Sort-Object Name -Descending | Select-Object -First 5 | Format-Table Name,FullName
Test-Path "$env:ANDROID_SDK_ROOT\platforms\android-17"

# If sdkmanager exists you can list installed packages
$sdkmanagerCandidate = if (Test-Path "$env:ANDROID_SDK_ROOT\tools\bin\sdkmanager.bat") { "$env:ANDROID_SDK_ROOT\tools\bin\sdkmanager.bat" } else { "$env:ANDROID_SDK_ROOT\cmdline-tools\bin\sdkmanager.bat" }
if(Test-Path $sdkmanagerCandidate){ & $sdkmanagerCandidate --list } else { Write-Host "sdkmanager not found; install Android command-line tools." }

# If you have a device connected, check its API level and WebView package
adb devices
adb shell getprop ro.build.version.sdk
adb shell pm list packages | Select-String -Pattern "webview|android.webview|com.android.webview" -SimpleMatch
```

Interpreting results & compatibility notes
- If `SpeechRecognition` and `navigator.mediaDevices.getUserMedia` are reported NO, the WebView cannot perform wake-word with Web Speech or record audio using Web APIs. Android 4.2's system WebView generally lacks these features. In that case you must use native plugins (Cordova plugins or a native Android Service) for microphone access and either a native hotword engine or a background SpeechRecognizer implementation.
- Cordova-Android version compatibility: if you need to target API 17 strictly, you may need to use an older `cordova-android` version that supports `minSdkVersion=17`. Newer `cordova-android` releases can change minimum supported SDK. If you want me to switch the project to an older cordova-android that is known to support API 17, tell me and I will prepare that.

Next steps I can perform for you
- Help you run the diagnostics and interpret the output (paste the command outputs here).
- Replace the Web-based wake-word flow with a Cordova native plugin approach (foreground service + native SpeechRecognizer or an offline hotword engine) so this works on Android 4.2 devices.
- Change the project to target an older `cordova-android` if you prefer to prioritize API 17 compatibility over newer platform tooling.
