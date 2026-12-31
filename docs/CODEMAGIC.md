# Build with GitHub and Codemagic

`codemagic.yaml` has four workflows:

| Workflow | Makes | Needs |
|---|---|---|
| `android-test` | APK to install by hand | Nothing |
| `android-store` | AAB for Google Play | Your keystore |
| `ios-check` | Shows that the iPhone app compiles | Nothing |
| `ios-store` | IPA, uploaded to App Store Connect and TestFlight | Apple Developer account |

These workflows have not been run yet. Start with `ios-check`: the iPhone app has never been compiled, because that needs a Mac.

## 1. GitHub

Make a **private** repository and push this folder. `config/app.json` must be in it, because the build reads the server address and the app id from there. It holds no password. If git ignores it, delete the line `/config/app.json` from `.gitignore`. Never push a `.jks`, `.p8`, `.p12` or `key.properties` file.

In Codemagic, add the application from GitHub and choose the `codemagic.yaml` configuration.

## 2. Android

1. Make the permanent key once, on your own computer, and keep the file and its passwords in two safe places:
   `keytool -genkey -v -keystore vartalo.jks -keyalg RSA -keysize 2048 -validity 10000 -alias vartalo`
2. Codemagic: Team settings > codemagic.yaml settings > Code signing identities > Android keystores. Upload it with the reference name `vartalo_keystore`.
3. Run `android-store` and upload the AAB in the Play Console.

Test APKs made without this key are signed with a debug key. Remove such an app from the phone before you install one signed with another key.

## 3. iPhone

1. Apple Developer > Identifiers: add an App ID with the bundle id from `config/app.json` (`APPLICATION_ID`). It must be the same in `codemagic.yaml` under `bundle_identifier`.
2. App Store Connect > Apps: make a new app with this bundle id.
3. App Store Connect > Users and Access > Integrations: make an API key with the role App Manager. Download the `.p8` file, which is possible only once.
4. Codemagic: Team settings > Team integrations > Developer Portal > Manage keys. Add the key with the name `vartalo_app_store_key`.
5. Codemagic: Code signing identities > iOS certificates: Generate certificate (distribution). In the Apple Developer account, make an App Store provisioning profile for the App ID with this certificate. Then Codemagic > iOS provisioning profiles > Fetch profiles.
6. Run `ios-store`. The build shows up in App Store Connect > TestFlight when Apple has processed it.

Apple accepts only builds made with Xcode 26 or later. `xcode: latest` takes care of that.

The app is for iPhone only, so no iPad screenshots are needed.

## 4. Before the stores

- Raise `version` in `pubspec.yaml` for each release. The build number rises by itself.
- `SERVER_EDITABLE` must be `false`.
- Phone notifications: fill in the `FIREBASE_...` values, see `README.md`.
