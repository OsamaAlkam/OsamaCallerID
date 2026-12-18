# Osama Alkam ID (iOS Caller ID)

A SwiftUI + CallKit Call Directory iOS app that identifies incoming callers and blocks unwanted numbers, featuring a custom **Osama Alkam** app icon.

## Wireless Install via TestFlight (GitHub Actions)

1. Push this folder to a GitHub repository.
2. In **App Store Connect**, create an app with bundle ID `com.osamaalkam.callerid` and App Group `group.com.osamaalkam.callerid` (and extension bundle ID `com.osamaalkam.callerid.CallDirectoryExtension`).
3. Add these **Repository Secrets** in GitHub (**Settings → Secrets and variables → Actions**):
   - `APPLE_TEAM_ID` — Your 10-character Apple Developer Team ID
   - `BUILD_CERTIFICATE_BASE64` — Base64-encoded Apple Distribution `.p12` certificate
   - `P12_PASSWORD` — Password for the `.p12` certificate
   - `APP_PROVISIONING_PROFILE_BASE64` — Base64-encoded App Store provisioning profile for `com.osamaalkam.callerid`
   - `EXT_PROVISIONING_PROFILE_BASE64` — Base64-encoded App Store provisioning profile for `com.osamaalkam.callerid.CallDirectoryExtension`
   - `KEYCHAIN_PASSWORD` — Any random password for the temporary CI keychain
   - `APPLE_API_KEY_ID` — App Store Connect API Key ID
   - `APPLE_API_ISSUER_ID` — App Store Connect API Issuer ID
   - `APPLE_API_KEY_P8` — Contents of your `AuthKey_<ID>.p8` file
4. Push to `main` (or trigger **Build & Upload to TestFlight** manually in the **Actions** tab).
5. Install wirelessly from the **TestFlight** app on your iPhone, then enable Caller ID in **Settings → Phone → Call Blocking & Identification → Osama Alkam ID**.
