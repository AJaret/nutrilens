# NutriLens mobile

Flutter client. Today it has login, register, a persisted session, onboarding, and today's meals (list, add, delete). Android is the platform verified so far; the code in `lib/` is cross-platform and the iOS runner is added separately.

## Run

Needs Flutter 3.50.3 (stable) and the API running (see the root README).

```sh
cd mobile
flutter pub get
flutter test
flutter run --dart-define=API_URL=http://localhost:18000/graphql
```

`API_URL` defaults to `http://localhost:18000/graphql`. To let a phone or emulator reach the API on your machine, forward the port first:

```sh
adb reverse tcp:18000 tcp:18000
```

Tokens are kept in the platform secure storage. Use plain HTTP only for the local API; release builds must point `API_URL` at an HTTPS endpoint.

If the Android emulator freezes when a screen opens, start it with software graphics: `emulator -avd <name> -gpu swiftshader_indirect -no-snapshot-load`.
