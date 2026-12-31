# GitStreak

A small macOS desktop widget that keeps your GitHub contribution streak in sight.

<p align="center">
  <img src="docs/widget.png" alt="GitStreak desktop widget" width="368">
</p>

There is also an [Android version](#android) with a home screen widget.

## Features

- Sized like a medium macOS widget (344×163 pt): current streak, today's status and a 20-week contribution grid
- Hover over a day to see its contribution count
- Click the widget to open the details window: switch the tracked GitHub user, see all statistics and change settings
- Evening reminder if you haven't contributed yet today (20:00 by default)
- Five languages: English (default), Türkçe, Deutsch, Español, 简体中文
- Right-click menu: Details, Refresh, Open GitHub Profile, Always on Top, Streak Reminder, Launch at Login, Quit
- Drag to move; the position is remembered. Data refreshes every 15 minutes and is cached for offline use.

### Details window

Opens when you click the widget: tracked user, every statistic (current/longest streak, this week/month/year, last 20 weeks, all time, best day, most active weekday), language and other settings.

<p align="center">
  <img src="docs/details.png" alt="GitStreak details window" width="400">
</p>

## Requirements

- macOS 15 or later
- Swift 6 toolchain (Xcode or just the Command Line Tools)
- A GitHub token, most easily via the [GitHub CLI](https://cli.github.com) (`gh auth login`)

## Install

```bash
./scripts/build-app.sh                       # builds build/GitStreak.app
ditto build/GitStreak.app /Applications/GitStreak.app
/Applications/GitStreak.app/Contents/MacOS/GitStreak --enable-login-item   # optional; undo with --disable-login-item
open /Applications/GitStreak.app
```

To update, quit GitStreak from its right-click menu, run `./scripts/build-app.sh` and copy it again with `ditto`.

## Authentication

GitStreak looks for a token in this order:

1. `GITHUB_TOKEN` environment variable
2. `~/.config/gitstreak/token`
3. `gh auth token`

If you're signed in with `gh`, nothing else is needed. The token is only kept in memory and sent to `api.github.com`.

When you track another user, only the contributions shown on their public profile are counted.

## Development

Render the widget or the details window to a PNG with real data:

```bash
swift build --build-system native
.build/debug/GitStreak --snapshot out.png [--light] [--details] [--lang en|tr|de|es|zh] [--hover]
```

All UI strings live in `Sources/GitStreak/Localization.swift` (Android: `Localization.kt`). When you add a string, add it to every language.

### Build notes (Command Line Tools without Xcode)

- The default `swift build` system fails here with "Unknown error parsing property list", so the scripts use `--build-system native`.
- The Command Line Tools don't ship the plugin for SwiftUI's `@State` macro. Keep view state in `Store` (`@Published`) instead of `@State`.

## Android

The Android app in [`android/`](android) has the same statistics, reminder and languages, plus a home screen widget that can be one or two rows high. It needs Android 8.0 or later.

<p align="center">
  <img src="docs/android-widget.png" alt="GitStreak Android widget in two rows and in one row" width="400">
  &nbsp;&nbsp;
  <img src="docs/android-details.png" alt="GitStreak Android app" width="260">
</p>

<p align="center"><sub>Shown with sample data.</sub></p>

There is no `gh` on a phone, so the app asks for a GitHub token on first launch. A [classic token](https://github.com/settings/tokens/new?scopes=read:user&description=GitStreak) with only the `read:user` scope is enough. It is stored encrypted with a key from the Android Keystore and only sent to `api.github.com`.

Data refreshes about every 30 minutes. Android may delay that, and the reminder, to save battery.

### Build and install

You need JDK 17 or later and the Android SDK (platform 36), with `ANDROID_HOME` set.

```bash
cd android
./gradlew installDebug          # build and install on a connected device
./gradlew testDebugUnitTest     # unit tests
./gradlew connectedDebugAndroidTest   # tests that need a device; uninstalls the app afterwards
```

### Release build

Create a keystore once and keep it safe: updates must be signed with the same key.

```bash
keytool -genkeypair -v -keystore release.jks -alias gitstreak -keyalg RSA -keysize 4096 -validity 10000
```

Then create `android/keystore.properties` (both files are ignored by git):

```properties
storeFile=release.jks
storePassword=…
keyAlias=gitstreak
keyPassword=…
```

`./gradlew assembleRelease` builds a signed APK, `./gradlew bundleRelease` an app bundle for Google Play. Without `keystore.properties`, the output is unsigned.

## License

MIT, see [LICENSE](LICENSE).
