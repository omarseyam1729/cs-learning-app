# CS Learning

An offline Android app for learning computer science: short lessons, predictions, and simulations you can play, pause, rewind and change. Lessons and questions are JSON, so new material doesn't need new code.

So far: operating systems, levels 0 to 6, with a CPU scheduler and a thread lab.

## Run it

Needs Flutter 3.50 and the Android SDK.

```sh
flutter pub get
flutter run                     # on a connected phone
flutter build apk --release     # build/app/outputs/flutter-apk/app-release.apk
```

## Check it

```sh
flutter analyze
flutter test
dart run tool/validate_content.dart
```

Reference images are in `test/images/`. After a deliberate change to a drawing, run `flutter test --update-goldens` and look at the difference before committing. To see whole lessons:

```sh
flutter test --update-goldens --dart-define=PREVIEW=true test/layout_light_test.dart
open build/preview
```

## Where things are

| Folder | Contents |
|---|---|
| `content/` | Lessons and questions. [How to write them](content/README.md) |
| `lib/content/` | Reads and checks packs. No Flutter imports, shared with the validator |
| `lib/sims/` | Simulations: a model with the rules, a painter, and a view with the controls |
| `lib/player/` | The timeline and the play, pause and scrub controls |
| `lib/screens/`, `lib/ui/` | Screens, blocks, question cards, colours |
| `lib/progress/` | What you've read and answered, in one file on the phone |

## Signing

Android only updates an installed app if the new version is signed with the same key. Put the key somewhere safe outside this folder and describe it in `android/key.properties`, which Git ignores:

```
storeFile=/path/to/cs-learning.jks
storePassword=…
keyAlias=cs-learning
keyPassword=…
```

Without that file, release builds use the debug key of the computer that made them.

## Licences

Atkinson Hyperlegible Next and Mono are under the SIL Open Font License, in `assets/fonts/OFL.txt`.
