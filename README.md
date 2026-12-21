# Ski Jump Spellers

A spelling game for kids in grades 1 to 4, built with Flutter and the Flame game engine. A skier races down a snowy hill. Each spelling word appears with letters missing, and the kid steers to the jump with the right letters. Get it right and the skier pulls off a trick.

iPhone and iPad first (portrait only). Android comes later.

## What's in the game

- **Words:** about 400 built-in words for grades 1 to 4, sorted into themed categories, plus lists you type in yourself. Every word has a sentence and a short definition.
- **Voices:** two recorded voices, Ruby and Zack, made with Google's Gemini voices. They hype each jump, say the word and read its sentence. If a clip is missing, the phone's own voice reads it instead.
- **Characters:** Zack and Ruby, plus four animals unlocked with stars: Penny the penguin, Benny the polar bear, Maple the moose and the Yeti. Each has two signature tricks.
- **Worlds:** Sunny Slopes is free. Northern Lights, Candy Cane Christmas and Ice Age Dinos are bought with snowflakes collected on runs.
- **Badges:** trophies with bronze, silver and gold levels, plus a few secrets.
- **Grown-up lock:** changing word lists and reading the privacy policy need a quick times-table question.

The spelling word is always the star: it's the biggest thing on screen, and a wrong spelling is never shown.

## Privacy

The app collects nothing. It has no accounts, ads or analytics, and doesn't send anything over the internet. Progress is saved only on the device. The policy is in [lib/data/privacy_policy.dart](lib/data/privacy_policy.dart), with a web copy in [docs/privacy-policy.html](docs/privacy-policy.html). Apple's privacy file is [ios/Runner/PrivacyInfo.xcprivacy](ios/Runner/PrivacyInfo.xcprivacy).

## Running it

You need Flutter (Dart 3.14 or newer) and Xcode.

```sh
flutter pub get
flutter run                 # on a simulator or a connected device
flutter test                # about 1,200 tests
flutter analyze
```

### Installing on a real device without losing progress

`flutter install` uninstalls the app first, which **wipes all saved progress** (badges, stars, snowflakes, worlds). Install over the top instead:

```sh
flutter build ios --release
xcrun devicectl device install app --device <device id> build/ios/iphoneos/Runner.app
```

`xcrun devicectl list devices` shows the device ids. A device that has never had a build signed for it, like a new iPad, needs one build through Xcode first so it gets registered:

```sh
xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Release \
  -destination 'id=<device id>' -allowProvisioningUpdates \
  -allowProvisioningDeviceRegistration build
```

Saved progress is one file, `Library/Preferences/com.niuniuStudios.skiJumpSpellers.plist`, in the app's data folder. `xcrun devicectl device copy from|to --domain-type appDataContainer` backs it up or restores it.

## Project layout

| Folder | What's there |
|---|---|
| [lib/game/](lib/game/) | The ski run: the Flame game, the skier, jumps, obstacles, scenery and the word sign. Speeds and timings are in [game_settings.dart](lib/game/game_settings.dart). |
| [lib/logic/](lib/logic/) | Game rules with no drawing: the order of each word (hype line, word, sentence, jump), badges, stars, snowflakes, worlds, word lists and saved progress. |
| [lib/screens/](lib/screens/) | Every screen: home, characters, words, trophies, shop, settings, privacy and the debug panel. |
| [lib/data/](lib/data/) | The word lists, characters, hype lines and privacy policy text. |
| [lib/services/](lib/services/) | Music, sound effects and the voices. |
| [assets/](assets/) | Art (characters, worlds, scenery, home screen), sounds, music, voice clips and fonts. Files in `raw/` folders and loose in `assets/Homepage/` are the original art; the game uses the built sheets. |
| [tools/](tools/) | Python scripts run on a computer, not in the app: they build the sprite sheets from the raw art and record and check the voice clips. |
| [tool/](tool/) | Scripts that made the sound effects. |
| [packages/flutter_tts/](packages/flutter_tts/) | A copy of the flutter_tts plugin with one fix: a short silence before each spoken line on iOS, so the first word isn't cut off. |
| [docs/](docs/) | The privacy policy web page, where the sounds came from, and the prompt used to write word sentences. |
| [test/](test/) | The tests. |

## Changing the art

The art was drawn as strips of poses. The scripts in `tools/` trim, line up and pack them into the sheets the game loads. Run them with the Python in `tools/.venv`, which has Pillow:

```sh
tools/.venv/bin/python tools/build_skier_sheet.py <character>   # zack, ruby, penny, benny, maple, yeti
tools/.venv/bin/python tools/build_theme_scenery.py
tools/.venv/bin/python tools/build_snowball_art.py
```

Each script's opening comment says what it reads and writes, and most also save a preview picture to check.

## Changing words or voices

Words, sentences and definitions are in `lib/data/grade_*_words.dart`; hype lines are in [lib/data/hype_lines.dart](lib/data/hype_lines.dart). After changing them, record the new clips:

```sh
python3 tools/build_voice.py                    # records only what's missing or changed
tools/.venv/bin/python tools/check_voice.py scan   # listens for cut-off words
tools/.venv/bin/python tools/check_voice.py fix    # records bad ones again
```

`build_voice.py` needs ffmpeg and a Google Cloud sign-in, or a `GEMINI_API_KEY` in the environment. Never commit a key. Its opening comment has the details, and it makes a page at `build/voice_review/index.html` for listening to every clip.

## Credits

- Music: [Flowerbed Fields](https://opengameart.org/content/flowerbed-fields-loop) by Zane Little Music (CC0).
- Where each sound effect came from: [docs/sounds.md](docs/sounds.md).
- Voices: Google Gemini text-to-speech.
