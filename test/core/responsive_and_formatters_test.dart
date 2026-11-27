import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/core/formatters.dart';
import 'package:media_saver/core/responsive.dart';

void main() {
  group('Responsive', () {
    test('screen size breakpoints', () {
      expect(Responsive.screenSizeFor(320), ScreenSize.compact);
      expect(Responsive.screenSizeFor(599), ScreenSize.compact);
      expect(Responsive.screenSizeFor(600), ScreenSize.medium);
      expect(Responsive.screenSizeFor(1023), ScreenSize.medium);
      expect(Responsive.screenSizeFor(1024), ScreenSize.expanded);
    });

    test('grid columns grow with width but stay between 2 and 6', () {
      expect(Responsive.gridColumnsFor(100), 2);
      expect(Responsive.gridColumnsFor(328), 2);
      expect(Responsive.gridColumnsFor(540), 3);
      expect(Responsive.gridColumnsFor(736), 4);
      expect(Responsive.gridColumnsFor(3000), 6);
    });

    test('phone, tablet and desktop layouts', () {
      const phone = Responsive(Size(360, 780));
      expect(phone.horizontalPadding, 16);
      expect(phone.gridColumns, 2);
      expect(phone.isLandscape, isFalse);

      const phoneLandscape = Responsive(Size(780, 360));
      expect(phoneLandscape.isLandscape, isTrue);
      expect(phoneLandscape.gridColumns, 3);

      const tablet = Responsive(Size(820, 1180));
      expect(tablet.horizontalPadding, 32);
      expect(tablet.gridColumns, 4);

      const desktop = Responsive(Size(1600, 1000));
      expect(desktop.horizontalPadding, 48);
      // Content is capped at 1200 px and centered.
      expect(desktop.sidePadding(desktop.maxContentWidth), 200);
      expect(desktop.gridColumns, 6);
    });

    test('forms are centered with a max width', () {
      const tablet = Responsive(Size(1000, 800));
      expect(tablet.sidePadding(tablet.maxFormWidth), 180);
      const phone = Responsive(Size(360, 800));
      expect(phone.sidePadding(phone.maxFormWidth), 16);
    });
  });

  group('formatters', () {
    test('formatBytes', () {
      expect(formatBytes(512), '512 B');
      expect(formatBytes(1536), '1.5 KB');
      expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
      expect(formatBytes(150 * 1024 * 1024), '150 MB');
      expect(formatBytes(3 * 1024 * 1024 * 1024), '3.0 GB');
    });

    test('formatDuration', () {
      expect(formatDuration(const Duration(seconds: 5)), '00:05');
      expect(formatDuration(const Duration(minutes: 3, seconds: 7)), '03:07');
      expect(formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
    });

    test('formatRelative', () {
      final now = DateTime(2026, 9, 28, 18, 50);
      expect(formatRelative(now.subtract(const Duration(seconds: 20)), now: now), 'Just now');
      expect(formatRelative(now.subtract(const Duration(minutes: 5)), now: now), '5 min ago');
      expect(formatRelative(now.subtract(const Duration(hours: 3)), now: now), '3 h ago');
      expect(formatRelative(DateTime(2026, 9, 27, 21, 15), now: now), 'Yesterday, 9:15 PM');
      expect(formatRelative(DateTime(2026, 9, 20, 8, 0), now: now), '20 Sep, 8:00 AM');
    });

    test('formatTime and formatShortDate', () {
      expect(formatTime(DateTime(2026, 9, 28, 18, 50)), '6:50 PM');
      expect(formatShortDate(DateTime(2026, 9, 28, 18, 50)), '28 Sep 2026');
    });

    test('formatDate', () {
      expect(formatDate(DateTime(2026, 9, 28, 14, 5)), '28 Sep, 2:05 PM');
    });
  });
}
