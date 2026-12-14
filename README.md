# MisMatch Wave

A music player for Android that plays songs from YouTube, SoundCloud and Bandcamp.
No account and no ads.

## Download

- [MisMatch Wave for 64-bit phones (most phones)](https://github.com/sapdhare/mismatch-wave/releases/latest/download/MisMatch-Wave-64bit-phones-arm64-v8a.apk)
- [MisMatch Wave for older 32-bit phones](https://github.com/sapdhare/mismatch-wave/releases/latest/download/MisMatch-Wave-32bit-phones-armeabi-v7a.apk)

Needs Android 7.0 or newer. Android asks you to allow installing apps from your browser the first time.

## Build

```bash
flutter build apk --release --split-per-abi
```

To sign a release with your own key, run `android/make-keystore.ps1` once.

## Good to know

This app is not affiliated with YouTube, SoundCloud or Bandcamp. It reads those sites without their official
apps, so playback can stop working when they change something.

## Licence

GNU General Public License v3.0, see [LICENSE](LICENSE).
