import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards native configuration that unit tests cannot execute: if any of
/// these break, sharing to the app, opening WhatsApp, the app icon or the
/// splash screen silently stop working on devices.
void main() {
  String read(String path) => File(path).readAsStringSync();

  const manifest = 'android/app/src/main/AndroidManifest.xml';
  const activity = 'android/app/src/main/kotlin/com/starkin/media_saver/MainActivity.kt';

  group('Android share sheet', () {
    test('the app accepts shared text (Instagram → Share → Media Saver)', () {
      final xml = read(manifest);
      expect(xml, contains('android.intent.action.SEND'));
      expect(xml, contains('android:mimeType="text/plain"'));
      expect(xml, contains('android.intent.category.DEFAULT'));
      expect(xml, contains('android:launchMode="singleTop"'),
          reason: 'shares while open must reach the running app via onNewIntent');
    });

    test('native and Dart use the same channels and methods', () {
      final kotlin = read(activity);
      final sharedLinks = read('lib/services/shared_link_service.dart');
      final launcher = read('lib/services/app_launcher.dart');

      expect(kotlin, contains('"com.starkin.media_saver/share"'));
      expect(sharedLinks, contains("'com.starkin.media_saver/share'"));
      for (final method in ['getInitialText', 'onSharedText']) {
        expect(kotlin, contains('"$method"'));
        expect(sharedLinks, contains("'$method'"));
      }
      expect(kotlin, contains('"com.starkin.media_saver/apps"'));
      expect(launcher, contains("'com.starkin.media_saver/apps'"));
      expect(kotlin, contains('"launch"'));
      expect(launcher, contains("'launch'"));
    });
  });

  test('WhatsApp packages are visible to the app (Android 11+)', () {
    final xml = read(manifest);
    expect(xml, contains('<package android:name="com.whatsapp" />'));
    expect(xml, contains('<package android:name="com.whatsapp.w4b" />'));
  });

  group('app icon', () {
    test('Android adaptive icon with foreground, background and monochrome', () {
      final xml = read('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml');
      expect(xml, contains('@drawable/ic_launcher_background'));
      expect(xml, contains('@drawable/ic_launcher_foreground'));
      expect(xml, contains('@drawable/ic_launcher_monochrome'));
      for (final density in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
        expect(File('android/app/src/main/res/mipmap-$density/ic_launcher.png').existsSync(), isTrue,
            reason: density);
        expect(File('android/app/src/main/res/drawable-$density/ic_launcher_foreground.png')
            .existsSync(), isTrue, reason: density);
      }
    });

    test('iOS icon set includes the App Store size', () {
      final dir = Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset');
      final names = dir.listSync().map((f) => f.uri.pathSegments.last).toList();
      expect(names, contains('Contents.json'));
      expect(names.any((n) => n.contains('1024')), isTrue);
    });
  });

  group('splash screen', () {
    test('Android uses the branded splash in light, dark and Android 12+', () {
      expect(read('android/app/src/main/res/values/styles.xml'), contains('launch_background'));
      expect(read('android/app/src/main/res/values-v31/styles.xml'),
          contains('android:windowSplashScreenAnimatedIcon'));
      expect(read('android/app/src/main/res/values-night-v31/styles.xml'),
          contains('android:windowSplashScreenBackground'));
      expect(File('android/app/src/main/res/drawable-xxxhdpi/splash.png').existsSync(), isTrue);
      expect(File('android/app/src/main/res/drawable-xxxhdpi/android12splash.png').existsSync(),
          isTrue);
    });

    test('iOS launch screen uses the splash image', () {
      expect(read('ios/Runner/Base.lproj/LaunchScreen.storyboard'), contains('LaunchImage'));
    });
  });

  test('the app name is "Media Saver" on both platforms', () {
    expect(read(manifest), contains('android:label="Media Saver"'));
    expect(read('ios/Runner/Info.plist'), contains('<string>Media Saver</string>'));
  });
}
