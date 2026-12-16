# Nyaya Mitra — Android Release Signing Guide

Release builds for Android (`flutter build apk --release` / `flutter build appbundle --release`) require a dedicated release or Play upload keystore configured via `frontend/android/key.properties`. Release builds will fail safely if `android/key.properties` is missing or incomplete rather than falling back to debug signing keys.

## 1. Generate a Dedicated Release / Upload Keystore

Run `keytool` outside the Git working tree (or in a gitignored location such as your user home directory):

```powershell
keytool -genkey -v `
  -keystore "$env:USERPROFILE\nyaya-mitra-upload.jks" `
  -storetype JKS `
  -keyalg RSA `
  -keysize 2048 `
  -validity 10000 `
  -alias nyaya-mitra-upload
```

Use a strong unique keystore password and key password, and never store passwords in shell history or source files.

## 2. Configure Gitignored `frontend/android/key.properties`

Create `frontend/android/key.properties` (already excluded from Git by both root `.gitignore` and `frontend/.gitignore`):

```properties
storePassword=<YOUR_KEYSTORE_PASSWORD>
keyPassword=<YOUR_KEY_PASSWORD>
keyAlias=nyaya-mitra-upload
storeFile=C:/Users/<your-user>/nyaya-mitra-upload.jks
```

*(Note: relative `storeFile` paths resolve relative to `frontend/android/`.)*

## 3. Register Release SHA Fingerprints for Google Sign-In

Google Sign-In validates the app's package name (`in.nyayamitra.app`) and signing certificate SHA-1 fingerprint:

1. Extract fingerprints from your release keystore (or copy Play App Signing certificate fingerprints from Google Play Console):
   ```powershell
   keytool -list -v -keystore "$env:USERPROFILE\nyaya-mitra-upload.jks" -alias nyaya-mitra-upload
   ```
2. Add the release SHA-1 (and SHA-256) fingerprint to the `in.nyayamitra.app` Android OAuth 2.0 Client in Google Cloud Console without modifying application IDs or package names.

## 4. Secure Backup Requirements

- Store an encrypted backup of the `.jks` keystore and its credentials in an offline password manager / vault separate from this repository.
- Losing the upload/release keystore prevents signing updates for distributed installs (or requires an upload-key reset request via Google Play Console).
- Never commit `key.properties`, `*.jks`, or `*.keystore` files to Git.
