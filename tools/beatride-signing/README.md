# Persistent BeatRide APK signing

Only the BeatRide Bike+ preview workflow uses this key; upstream OpenRide builds are unaffected. The first permanently signed APK will likely not update an older, runner-debug-signed installation. Back up app data and local music before any uninstall/reinstall. Do not uninstall automatically.

## One-time local setup (repository owner)

On Windows, install GitHub CLI and Java JDK 21 if necessary. Sign in with `gh auth login`, using the Geniusness account. Run `setup-beatride-signing.ps1` locally after reviewing it. The script creates a password-protected PKCS12 key under `%LOCALAPPDATA%\BeatRideSigning\beatride.p12` and asks you to back up the key and password before uploading. It uses GitHub CLI to create the Actions repository secrets `BEATRIDE_KEYSTORE_BASE64` and `BEATRIDE_KEYSTORE_PASSWORD` via stdin. It refuses to overwrite existing secrets. Retain the encrypted keystore somewhere secure and its password separately in a password manager.

Never commit the keystore, password, or encoded keystore. Do not send these values in chat. GitHub Actions secrets are not a backup because their values cannot be retrieved.

After setup, go to Actions > BeatRide Bike+ preview > Run workflow on beatride-dev. The workflow refuses to publish a preview without both secrets, signs the compiled APK using Android apksigner, verifies the certificate matches the supplied key, and includes its public SHA-256 certificate fingerprint in SIGNING-CERT.txt. Compare the fingerprint against the original key and future builds. The intermediate Gradle debug APK is never uploaded.

If only one secret was created because of an interrupted setup, do not regenerate the key. Confirm the existing secret names and restore the missing one from the same local key/password. If the key is lost, a new key cannot update the existing app in place.
