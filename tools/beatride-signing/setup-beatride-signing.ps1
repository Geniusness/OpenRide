# Run locally on Windows. Prerequisites: GitHub CLI (gh) and Java JDK (keytool).
# No private key or password is written to the repository or printed.
$ErrorActionPreference = 'Stop'
$repo = 'Geniusness/OpenRide'
$names = @('BEATRIDE_KEYSTORE_BASE64','BEATRIDE_KEYSTORE_PASSWORD')
$gh = (Get-Command gh -ErrorAction Stop).Source
$keytool = (Get-Command keytool -ErrorAction Stop).Source
& $gh auth status
if ($LASTEXITCODE -ne 0) { throw 'Run gh auth login first, then retry.' }
$login = (& $gh api user --jq .login).Trim()
if ($LASTEXITCODE -ne 0 -or $login -ine 'Geniusness') { throw 'Sign into GitHub CLI as Geniusness before continuing.' }
$raw = & $gh secret list --repo $repo --app actions --json name --jq '.[].name'
if ($LASTEXITCODE -ne 0) { throw 'Could not list repository secrets. Check GitHub authorization.' }
$existing = @($raw | Where-Object { $_ -in $names })
if ($existing.Count -gt 0) {
    throw 'Signing secrets already exist. No secret was changed. Do not overwrite them; confirm ownership and recovery of the original key first.'
}
$dir = Join-Path $env:LOCALAPPDATA 'BeatRideSigning'
$keystore = Join-Path $dir 'beatride.p12'
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$secure = Read-Host 'Enter a strong signing password (save it in your password manager)' -AsSecureString
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
    $env:BEATRIDE_SETUP_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
    if ($env:BEATRIDE_SETUP_PASSWORD.Length -lt 16 -or $env:BEATRIDE_SETUP_PASSWORD -notmatch '^[!-~]+$') {
        throw 'Use at least 16 printable ASCII characters without spaces.'
    }
    if (-not (Test-Path -LiteralPath $keystore)) {
        & $keytool -genkeypair -keystore $keystore -storetype PKCS12 -storepass:env BEATRIDE_SETUP_PASSWORD -keypass:env BEATRIDE_SETUP_PASSWORD -alias beatride -keyalg RSA -keysize 3072 -sigalg SHA256withRSA -validity 10950 -dname 'CN=BeatRide Preview, O=Geniusness' -noprompt
        if ($LASTEXITCODE -ne 0) { throw 'Could not generate the signing key.' }
    } else {
        Write-Host 'Reusing existing local signing key; it will not be replaced.'
    }
    & $keytool -list -keystore $keystore -storetype PKCS12 -storepass:env BEATRIDE_SETUP_PASSWORD -alias beatride
    if ($LASTEXITCODE -ne 0) { throw 'Could not open the signing key with that password.' }
    Write-Host "Back up the encrypted key file: $keystore"
    Write-Host 'Keep the password in your password manager. Never share these in chat.'
    $confirm = Read-Host 'Type YES after saving the password and backing up the key'
    if ($confirm -cne 'YES') { throw 'Stopped before uploading secrets; local key retained.' }
    # gh encrypts values locally. Use stdin, never a command-line argument.
    [Convert]::ToBase64String([IO.File]::ReadAllBytes($keystore)) | & $gh secret set BEATRIDE_KEYSTORE_BASE64 --repo $repo --app actions
    if ($LASTEXITCODE -ne 0) { throw 'Key upload failed. Local key retained.' }
    $env:BEATRIDE_SETUP_PASSWORD | & $gh secret set BEATRIDE_KEYSTORE_PASSWORD --repo $repo --app actions
    if ($LASTEXITCODE -ne 0) { throw 'Password upload failed. The key secret may already exist; retain your original key and password.' }
    & $gh secret list --repo $repo --app actions
    if ($LASTEXITCODE -ne 0) { throw 'Secrets uploaded, but listing failed. Verify in GitHub Settings.' }
    Write-Host 'Done. Persistent BeatRide signing key configured.'
} finally {
    Remove-Item Env:BEATRIDE_SETUP_PASSWORD -ErrorAction SilentlyContinue
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
    $secure.Dispose()
}
