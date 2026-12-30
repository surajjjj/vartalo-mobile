# Vartalo mobile app

Flutter app for Android and iPhone. It uses the same API as the web app (`/api/v1`, bearer token from `/auth/token`).

## Works now

- Login with two-step verification, forgotten password, logout. The token is kept in the Android Keystore or the iPhone Keychain.
- Home: tasks still to do, staff and team counts, plan and limits, announcements.
- Staff: search, role, job title, suspend, remove, invitations.
- Teams and departments.
- My account: name, password, two-step verification, devices, login history, company profile.
- Inbox: chats with live updates, photos and files, private notes, saved replies, templates, new chats, assignment, status, priority, tags, customer details. The tab shows when the server has the inbox and the role allows it.
- Hindi and English, light and dark. Each person sees only what their role allows.

New accounts, invitations and password links open on the website.

## Not built yet

- Recording voice notes, and playing audio inside the app. Audio opens in another app.
- Push notifications: need a Firebase project (Android, iPhone) and an Apple push key.

## Set up

1. Install Flutter 3.50 or later. iPhone builds need a Mac with Xcode.
2. `cp config/app.example.json config/app.json` and fill it in. This is the only place with a brand, a server address or an application id. It is not in git.
3. Android release signing: put `android/key.properties` in place with `storeFile`, `storePassword`, `keyAlias`, `keyPassword`.

| Key in `config/app.json` | Meaning |
|---|---|
| `SERVER_URL` | Address of the platform, `https://...` |
| `SERVER_EDITABLE` | `true` shows "Server address" on the login screen. For test builds. Use `false` for the store |
| `APPLICATION_ID` | Android application id and iPhone bundle id. It can never change after the first store release |
| `APP_NAME`, `SUPPORT_EMAIL` | Shown in the app |

## Build

```sh
tool/build.sh apk         # to share and test
tool/build.sh appbundle   # for Google Play
tool/build.sh ipa         # on a Mac
```

Raise `version` in `pubspec.yaml` for every release.

## Check

```sh
flutter analyze && flutter test
```

## Where things are

| Path | What |
|---|---|
| `lib/api.dart` | HTTP, errors, ended logins |
| `lib/state.dart` | Login, organization, language, theme |
| `lib/strings.dart` | Error texts and roles in Hindi. Other texts sit in the screens as `t('हिन्दी', 'English')` |
| `lib/theme.dart`, `lib/widgets.dart` | Colours of the web design system, shared parts |
| `lib/live.dart` | Live connection to the inbox (Pusher protocol) |
| `lib/screens/` | One file for each part |
| `tool/` | Build, icons, font |

Font: Anek Devanagari, SIL Open Font License, with its line height metrics changed by `tool/font.py`.
