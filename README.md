# AppTransactionProbe

A focused macOS TestFlight probe for diagnosing StoreKit `AppTransaction.shared`
behavior.

The app exercises two StoreKit APIs:

- `AppStore.deviceVerificationID`
- `AppTransaction.shared`

It is intended for Apple Developer Forums / DTS repros where a macOS TestFlight
build can produce a `deviceVerificationID` but `AppTransaction.shared` fails.

## App Store Connect Setup

- Bundle ID: `com.soundcity.AppTransactionProbe`
- App Store Connect app ID used for the original repro: `6769568350`
- Version: `1.0`
- Current build number: `2`

## Run Locally

```sh
xcodebuild build \
  -project AppTransactionProbe.xcodeproj \
  -scheme AppTransactionProbe \
  -destination 'platform=macOS,arch=arm64' \
  CODE_SIGNING_ALLOWED=NO
```

Local debug builds may not reproduce TestFlight behavior. The primary repro path
is a macOS TestFlight build installed through the TestFlight app.

## Archive for TestFlight

```sh
xcodebuild archive \
  -project AppTransactionProbe.xcodeproj \
  -scheme AppTransactionProbe \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$PWD/build/AppTransactionProbe.xcarchive" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM=74CZZLAN42
```

Then export/upload:

```sh
plutil -create xml1 /tmp/apptransaction-probe-upload-options.plist
/usr/libexec/PlistBuddy \
  -c 'Add :method string app-store-connect' \
  -c 'Add :destination string upload' \
  -c 'Add :teamID string 74CZZLAN42' \
  -c 'Add :signingStyle string automatic' \
  -c 'Add :manageAppVersionAndBuildNumber bool false' \
  -c 'Add :uploadSymbols bool true' \
  -c 'Add :testFlightInternalTestingOnly bool true' \
  /tmp/apptransaction-probe-upload-options.plist

xcodebuild -exportArchive \
  -archivePath "$PWD/build/AppTransactionProbe.xcarchive" \
  -exportPath "$PWD/build/upload" \
  -exportOptionsPlist /tmp/apptransaction-probe-upload-options.plist \
  -allowProvisioningUpdates
```

## Expected Output

The app prints sanitized diagnostic lines only. On failure it unwraps
`StoreKitError.networkError(URLError)` and reports the underlying `URLError`
code and description.
