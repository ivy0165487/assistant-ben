<#
PowerShell build script for Assistant Ben Cordova app

What it does:
- Installs npm deps and cordova (if missing)
- Adds android@10.1.2 platform (removes existing android platform first)
- Runs a release build
- Finds build-tools zipalign/apksigner and runs zipalign + apksigner
- Optionally creates a keystore if you don't have one
- Optionally installs the signed APK via adb

Usage (run from project root):
  .\build_apk.ps1

Prereqs: Node.js/npm, JDK 11+, Android SDK (set ANDROID_SDK_ROOT), adb in PATH
#>

Set-StrictMode -Version Latest

function ExitWith($msg){ Write-Host $msg -ForegroundColor Red; exit 1 }

Write-Host "Assistant Ben: simplified one-command build starting..." -ForegroundColor Cyan

# Default environment overrides (use your provided paths if not already set)
$defaultSdk = 'C:\Users\oleht\AppData\Local\Android\Sdk'
$defaultJava = 'C:\Program Files\jdk-17.0.17+10'
if(-not $env:ANDROID_SDK_ROOT){ $env:ANDROID_SDK_ROOT = $defaultSdk }
if(-not $env:ANDROID_HOME){ $env:ANDROID_HOME = $env:ANDROID_SDK_ROOT }
if(-not $env:JAVA_HOME){ $env:JAVA_HOME = $defaultJava }

Write-Host "ANDROID_SDK_ROOT=$env:ANDROID_SDK_ROOT"
Write-Host "JAVA_HOME=$env:JAVA_HOME"

if(-not (Test-Path package.json)){ ExitWith "package.json not found. Run from project root." }

# npm deps
Write-Host "Running npm install..."
npm install

# Ensure cordova installed
if(-not (Get-Command cordova -ErrorAction SilentlyContinue)){
  Write-Host "Installing cordova globally..."
  npm install -g cordova
}

# Ensure Gradle exists; if not, download a portable distribution for this session
if(-not (Get-Command gradle -ErrorAction SilentlyContinue)){
  Write-Host "Gradle not found. Downloading portable Gradle (temporary)..."
  $gradleVersion = '8.5.1'
  $zipUrl = "https://services.gradle.org/distributions/gradle-$gradleVersion-bin.zip"
  $zipFile = Join-Path $env:TEMP "gradle-$gradleVersion.zip"
  Invoke-WebRequest -Uri $zipUrl -OutFile $zipFile -UseBasicParsing
  $dest = 'C:\Gradle'
  if(-not (Test-Path $dest)){ New-Item -ItemType Directory -Path $dest | Out-Null }
  Expand-Archive -Path $zipFile -DestinationPath $dest -Force
  $gradleBin = Join-Path $dest "gradle-$gradleVersion\bin"
  $env:Path = $gradleBin + ';' + $env:Path
  Write-Host "Gradle added to PATH for this session"
}

Write-Host "gradle -v ->"; gradle -v | Select-Object -First 5

# Ensure Android SDK exists
$sdkRoot = $env:ANDROID_SDK_ROOT
if(-not (Test-Path $sdkRoot)){ ExitWith "Android SDK not found at $sdkRoot" }

# Remove and add platform (force clean)
if(Test-Path .\platforms\android){
  Try{ cordova platform remove android } Catch {}
}
Write-Host "Adding android@10.1.2 platform..."
cordova platform add android@10.1.2 --no-fetch
if($LASTEXITCODE -ne 0){ ExitWith "Failed to add android platform." }

Write-Host "Building release APK (non-interactive)... This may take several minutes."
cordova build android --release
if($LASTEXITCODE -ne 0){ ExitWith "Cordova build failed." }

# Locate unsigned APK
$unsignedApk = "platforms\android\app\build\outputs\apk\release\app-release-unsigned.apk"
if(-not (Test-Path $unsignedApk)){ ExitWith "Unsigned APK not found at $unsignedApk" }
Write-Host "Unsigned APK: $unsignedApk"

# Find build-tools with zipalign/apksigner
$buildToolsRoot = Join-Path $sdkRoot 'build-tools'
if(-not (Test-Path $buildToolsRoot)){ ExitWith "Build-tools directory missing under SDK root: $buildToolsRoot" }
$buildTools = Get-ChildItem -Path $buildToolsRoot -Directory | Sort-Object Name -Descending
if($buildTools.Count -eq 0){ ExitWith "No build-tools found in $buildToolsRoot" }

$found = $null
foreach($dir in $buildTools){ if(Test-Path (Join-Path $dir.FullName 'zipalign.exe') -and Test-Path (Join-Path $dir.FullName 'apksigner.exe')){ $found = $dir; break } }
if($found -eq $null){ ExitWith "zipalign/apksigner not found in any build-tools folder." }
$buildToolsPath = $found.FullName
Write-Host "Using build-tools: $($found.Name)"

$zipalign = Join-Path $buildToolsPath 'zipalign.exe'
$apksigner = Join-Path $buildToolsPath 'apksigner.exe'

# Align APK
$alignedApk = Join-Path (Get-Location) 'app-release-unsigned-aligned.apk'
Write-Host "Zipaligning..."
& $zipalign -v -p 4 $unsignedApk $alignedApk
if($LASTEXITCODE -ne 0){ ExitWith "zipalign failed." }

# Create default keystore if missing (non-interactive)
$keystorePath = Join-Path (Get-Location) 'my-release-key.keystore'
if(-not (Test-Path $keystorePath)){
  Write-Host "Creating default keystore at $keystorePath"
  $ksAlias = 'assistantben'
  $ksPass = 'assistantbenpass'
  $keyPass = $ksPass
  $dname = 'CN=Assistant Ben, OU=Dev, O=Self, L=Unknown, S=Unknown, C=US'
  $keytool = Join-Path $env:JAVA_HOME 'bin\keytool.exe'
  if(-not (Test-Path $keytool)){ ExitWith "keytool not found at $keytool" }
  & $keytool -genkeypair -alias $ksAlias -keyalg RSA -keysize 2048 -validity 10000 -keystore $keystorePath -storepass $ksPass -keypass $keyPass -dname $dname
  if($LASTEXITCODE -ne 0){ ExitWith "keytool failed to generate keystore." }
}

# Sign APK
$signedApk = Join-Path (Get-Location) 'app-release-signed.apk'
Write-Host "Signing APK..."
$ksPassStr = 'assistantbenpass'
$keyPassStr = 'assistantbenpass'
& $apksigner sign --ks $keystorePath --ks-pass pass:$ksPassStr --key-pass pass:$keyPassStr --out $signedApk $alignedApk
if($LASTEXITCODE -ne 0){ ExitWith "apksigner failed to sign APK." }

Write-Host "Signed APK created: $signedApk" -ForegroundColor Green
Write-Host "Done. You can install with: adb install -r $signedApk"

& $zipalign -v -p 4 $unsignedApk $alignedApk
if($LASTEXITCODE -ne 0){ Write-ErrAndExit "zipalign failed." }

# Ask for keystore or create one
$keystoreDefault = Join-Path (Get-Location) 'my-release-key.keystore'
$useExisting = Read-Host "Do you have an existing keystore to sign the APK? (y/n) [n]"
if([string]::IsNullOrWhiteSpace($useExisting)){ $useExisting = 'n' }

if($useExisting -match '^[Yy]'){
  $keystorePath = Read-Host "Enter path to keystore file"
  if(-not (Test-Path $keystorePath)){ Write-ErrAndExit "Keystore not found at $keystorePath" }
} else {
  Write-Host "Creating a new keystore at: $keystoreDefault"
  $ksAlias = Read-Host "Enter key alias (default: assistantben)"; if([string]::IsNullOrWhiteSpace($ksAlias)){ $ksAlias = 'assistantben' }
  $ksPass = Read-Host "Enter keystore password (will be used non-interactively)"
  $keyPass = Read-Host "Enter key password (press Enter to use same as keystore password)"
  if([string]::IsNullOrWhiteSpace($keyPass)){ $keyPass = $ksPass }

  $dname = Read-Host "Enter distinguished name for the certificate (e.g. CN=Assistant Ben, OU=Dev, O=Me, L=City, S=State, C=US)"
  if([string]::IsNullOrWhiteSpace($dname)){ $dname = 'CN=Assistant Ben, OU=Dev, O=Self, L=Unknown, S=Unknown, C=US' }

  # Run keytool to generate a keystore
  $keytool = Join-Path $env:JAVA_HOME 'bin\keytool.exe'
  if(-not (Test-Path $keytool)){ Write-ErrAndExit "keytool not found at $keytool" }

  & $keytool -genkeypair -alias $ksAlias -keyalg RSA -keysize 2048 -validity 10000 -keystore $keystoreDefault -storepass $ksPass -keypass $keyPass -dname $dname
  if($LASTEXITCODE -ne 0){ Write-ErrAndExit "keytool failed to generate keystore." }
  $keystorePath = $keystoreDefault
}

Write-Host "Signing APK with apksigner..."

# Read keystore and key passwords securely and convert to plain string for apksigner command
$ksPassPlain = Read-Host "Enter keystore password for signing (input hidden)" -AsSecureString
$keyPassPlain = Read-Host "Enter key password (input hidden)" -AsSecureString
function ConvertFrom-SecureStringToPlain([System.Security.SecureString] $s){
  $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
  try{ return [Runtime.InteropServices.Marshal]::PtrToStringAuto($ptr) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}
$ksPassStr = ConvertFrom-SecureStringToPlain $ksPassPlain
$keyPassStr = ConvertFrom-SecureStringToPlain $keyPassPlain

& $apksigner sign --ks $keystorePath --ks-pass pass:$ksPassStr --key-pass pass:$keyPassStr --out $signedApk $alignedApk
if($LASTEXITCODE -ne 0){ Write-ErrAndExit "apksigner failed to sign APK." }

Write-Host "APK signed: $signedApk" -ForegroundColor Green

# Optional install via adb
$doInstall = Read-Host "Install APK on connected device via adb now? (y/n) [n]"
if($doInstall -match '^[Yy]'){
  if(-not (Get-Command adb -ErrorAction SilentlyContinue)){ Write-ErrAndExit "adb not found in PATH." }
  & adb install -r $signedApk
  if($LASTEXITCODE -ne 0){ Write-ErrAndExit "adb install failed." }
  Write-Host "APK installed on device." -ForegroundColor Green
}

Write-Host "Build script finished. Final signed APK: $signedApk" -ForegroundColor Cyan
