# Creates the key that signs MisMatch Wave releases, once. You type the password; it goes only into the key file and
# android/key.properties (ignored by git). Lose either the key file or the password and friends can no longer update:
# they would have to uninstall first. Back both up.
$ErrorActionPreference = 'Stop'
$store = Join-Path $env:USERPROFILE 'MisMatchWave-release.jks'
$props = Join-Path $PSScriptRoot 'key.properties'
if (Test-Path $store) { throw "A key already exists at $store. Not overwriting it." }
if (Test-Path $props) { throw "$props already exists. Not overwriting it." }

$keytool = @(
    "$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe",
    "$env:JAVA_HOME\bin\keytool.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $keytool) { throw 'keytool not found: install Android Studio or set JAVA_HOME.' }

function Read-Plain($prompt) {
    $secure = Read-Host $prompt -AsSecureString
    [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
}
$password = Read-Plain 'New key password (8 or more letters, digits or symbols)'
if ($password -cnotmatch '^[\x21-\x7E]{8,}$') { throw 'Use 8 or more characters: letters, digits, symbols; no spaces.' }
if ($password -cne (Read-Plain 'Type it again')) { throw 'The two passwords differ.' }

# Passed through the environment so it never appears on a command line.
$env:WAVE_KEYPASS = $password
try {
    # keytool reports progress on stderr, which 'Stop' would treat as a failure.
    $ErrorActionPreference = 'Continue'
    & $keytool -genkeypair -keystore $store -storetype PKCS12 -alias wave -keyalg RSA -keysize 4096 -validity 10000 `
        -dname 'CN=MisMatch Wave' -storepass:env WAVE_KEYPASS -keypass:env WAVE_KEYPASS
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE -ne 0) { throw 'keytool failed.' }
} finally {
    Remove-Item Env:WAVE_KEYPASS
}

# Java reads this file as a properties file: a backslash in the password must be doubled.
$escaped = $password.Replace('\', '\\')
Set-Content -Path $props -Encoding ascii -Value @(
    "storeFile=$($store.Replace('\', '/'))",
    "storePassword=$escaped",
    "keyPassword=$escaped",
    'keyAlias=wave'
)

Write-Host ''
Write-Host "Done. Key file: $store"
Write-Host 'Now copy that file AND the password somewhere safe, not only on this PC.'
