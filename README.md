# Media Saver

A Flutter app for Android and iOS that saves Instagram videos and WhatsApp photo and video statuses. It has no login and no backend. Everything runs on the device.

## Features

- **Instagram tab**: paste a post, reel or IGTV link. The link is validated, then tapping **Download** saves the video to the phone gallery (album *Media Saver Instagram*) and to the in-app Instagram collection.
- **WhatsApp tab**: lists the photo and video statuses you have viewed in WhatsApp, newest first, with All/Videos/Photos filters. The list updates by itself while the tab is open: it watches the status folders for changes, re-scans every 4 seconds as a backup, and re-scans when you return to the app. A status that is watched again after it expired comes back at the top. You can save any status to the gallery (album *Media Saver WhatsApp*). The **Saved** section shows the WhatsApp collection.
- **Share to the app**: in Instagram tap *Share → Media Saver*. The app opens the Instagram tab and starts the download straight away (Android).
- **Copied links**: when you open the app with an Instagram link on the clipboard, a one-tap *Download* banner appears. It never suggests the same link twice, or a video you already have.
- **Collections**: play, share (system share sheet, including WhatsApp status and Instagram), open the original post in Instagram, or remove.
- **WhatsApp first run**: a step-by-step guide explains the file-access permission before Android asks. *Open WhatsApp* shortcuts appear on the empty screens.
- **Branding**: an adaptive app icon and splash screen (light, dark, Android 12+). Regenerate with `python tool/generate_branding.py`, then `dart run flutter_launcher_icons` and `dart run flutter_native_splash:create`.
- Layouts adapt to screen size using `MediaQuery` (see `lib/core/responsive.dart`): phones, landscape, tablets, and large text.

## Structure

```
lib/
  core/         URL validation, responsive helpers, errors, formatters
  models/       SavedMedia, WhatsAppStatus, MediaSource
  services/     Instagram extractor, downloader, media library, gallery, WhatsApp
  controllers/  InstagramDownloadController, WhatsAppController (ChangeNotifier)
  ui/           home page, Instagram tab, WhatsApp tab, video player, widgets
test/           unit, controller (end-to-end pipeline) and widget tests
tool/           live_check.dart: manual check against the real instagram.com
```

## Running

```
flutter pub get
flutter test          # 268 tests
flutter run
```

## Typography

The app uses only **Inter** (v4.1, SIL Open Font License), bundled in `assets/fonts/inter/` in weights 400, 500, 600 and 700. It is set once as `ThemeData.fontFamily`, so the app looks the same on every device, whatever system font the user has chosen. The user's text-size (accessibility) setting still applies. The font's license appears on Flutter's licenses page. `test/widgets/typography_test.dart` fails if any text on any screen renders in another font.

## Platform notes

- **Instagram**: Instagram has no official download API. The app loads the post's public embed page (`/p/<code>/embed/captioned/`) and sends the `Sec-Fetch-Dest: iframe` headers a browser sends for an embedded post. Without those headers Instagram returns the logged-out page with no video. The embed page gives the video URL and the owner's username. The public GraphQL endpoint and the post page are fallbacks, but in September 2026 both need a login. This only works for public posts. Posts that can't be downloaded get a specific reason: a photo, a photo-only carousel, deleted or private, or a reel whose owner disabled sharing outside Instagram (common with licensed music). Instagram withholds that last kind from every logged-out request. To check it against the live site, run `dart run tool/live_check.dart <link> --download`.
- **WhatsApp statuses have no sender name**: WhatsApp saves each status as a file with a random name. The sender is recorded only in WhatsApp's private database, which other apps can't read. So statuses are listed by time, with a preview frame for each.
- **WhatsApp statuses (Android only)**: statuses are read from WhatsApp's local `.Statuses` folder. On Android 11 and later this needs the *All files access* permission (`MANAGE_EXTERNAL_STORAGE`). Google Play restricts that permission, so a Play Store release would have to move to the Storage Access Framework. iOS does not let apps read WhatsApp's files, and the app says so on that tab.
- **Share to the app on iOS** needs a Share Extension target set up in Xcode. The Dart side is already platform-neutral (`SharedLinkService`).
- **Android SDK**: `permission_handler_android` compiles against API 37. The Gradle files point to the installed `android-37.0` platform.
