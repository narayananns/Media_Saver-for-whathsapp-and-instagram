import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/core/app_exception.dart';
import 'package:media_saver/models/media.dart';
import 'package:media_saver/services/whatsapp/storage_permission.dart';
import 'package:media_saver/services/whatsapp/whatsapp_status_service.dart';
import 'package:media_saver/ui/home_page.dart';
import 'package:media_saver/controllers/whatsapp_controller.dart';
import 'package:media_saver/ui/player/photo_viewer_page.dart';
import 'package:media_saver/ui/whatsapp/status_access_guide.dart';
import 'package:media_saver/ui/whatsapp/whatsapp_tab.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

Future<void> _openWhatsApp(WidgetTester tester, TestServices services) async {
  await tester.pumpApp(services);
  await tester.tap(find.byKey(HomePage.whatsappTabKey));
  await tester.pumpAndSettle();
}

TestServices _withStatuses(List<WhatsAppStatus> statuses) => TestServices(
      whatsApp: FakeWhatsAppStatusService(
        result: StatusScanResult(folderFound: true, statuses: statuses),
      ),
    );

void main() {
  photoAndLiveTests();
  thumbnailTests();

  testWidgets('lists viewed statuses with a download button each', (tester) async {
    await _openWhatsApp(
        tester, _withStatuses([fakeStatus('a.mp4'), fakeStatus('b.mp4', minutesAgo: 5)]));

    expect(find.text('Recent statuses'), findsOneWidget);
    expect(find.byKey(const Key('save-a.mp4')), findsOneWidget);
    expect(find.byKey(const Key('save-b.mp4')), findsOneWidget);
    expect(find.byTooltip('Download'), findsNWidgets(2));
  });

  testWidgets('saving a status marks it saved and adds it to the Saved section',
      (tester) async {
    final services = _withStatuses([fakeStatus('a.mp4')]);
    await _openWhatsApp(tester, services);

    await tester.tap(find.byTooltip('Download'));
    await tester.pumpAndSettle();

    expect(find.text('Status saved to your gallery and WhatsApp collection.'), findsOneWidget);
    expect(find.byTooltip('Saved'), findsOneWidget);
    expect(services.library.items(MediaSource.whatsapp).single.name, 'wa_a.mp4');
    expect(services.library.items(MediaSource.instagram), isEmpty);

    await tester.tap(find.byKey(WhatsAppTab.savedSegmentKey));
    await tester.pumpAndSettle();

    expect(find.text('WhatsApp collection'), findsOneWidget);
    expect(find.text('wa_a.mp4'), findsOneWidget);

    // WhatsApp videos have no Instagram post to open.
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('Play'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);
    expect(find.text('Open in Instagram'), findsNothing);
  });

  testWidgets('already saved statuses show as saved', (tester) async {
    final services = _withStatuses([fakeStatus('a.mp4')])
      ..library.seed(MediaSource.whatsapp, 'wa_a.mp4');
    await _openWhatsApp(tester, services);

    expect(find.byTooltip('Saved'), findsOneWidget);
    expect(find.byTooltip('Download'), findsNothing);
  });

  testWidgets('gallery failure is explained but the status is kept in the app',
      (tester) async {
    final services = _withStatuses([fakeStatus('a.mp4')])
      ..library.galleryError = 'Gallery access was denied.';
    await _openWhatsApp(tester, services);

    await tester.tap(find.byTooltip('Download'));
    await tester.pumpAndSettle();

    expect(find.text('Status saved in the app. Gallery access was denied.'), findsOneWidget);
  });

  testWidgets('asks for storage access and loads statuses once granted', (tester) async {
    final services = _withStatuses([fakeStatus('a.mp4')]);
    services.permission
      ..checkResult = StorageAccess.denied
      ..requestResult = StorageAccess.granted;
    await _openWhatsApp(tester, services);

    expect(find.text('Save WhatsApp statuses'), findsOneWidget);
    await tester.ensureVisible(find.byKey(StatusAccessGuide.actionKey));
    await tester.tap(find.byKey(StatusAccessGuide.actionKey));
    await tester.pumpAndSettle();

    expect(services.permission.requests, 1);
    expect(find.byKey(const Key('save-a.mp4')), findsOneWidget);
  });

  testWidgets('permanently denied access offers the settings screen', (tester) async {
    final services = TestServices();
    services.permission.checkResult = StorageAccess.permanentlyDenied;
    await _openWhatsApp(tester, services);

    expect(find.text('Open settings'), findsOneWidget);
    await tester.ensureVisible(find.byKey(StatusAccessGuide.actionKey));
    await tester.tap(find.byKey(StatusAccessGuide.actionKey));
    await tester.pumpAndSettle();

    expect(services.permission.settingsOpened, 1);
  });

  testWidgets('re-checks access when returning from settings', (tester) async {
    final services = _withStatuses([fakeStatus('a.mp4')]);
    services.permission.checkResult = StorageAccess.permanentlyDenied;
    await _openWhatsApp(tester, services);
    expect(find.text('Open settings'), findsOneWidget);

    services.permission.checkResult = StorageAccess.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('save-a.mp4')), findsOneWidget);
  });

  testWidgets('explains when WhatsApp is not installed', (tester) async {
    await _openWhatsApp(
      tester,
      TestServices(
        whatsApp: FakeWhatsAppStatusService(
            result: const StatusScanResult(folderFound: false, statuses: [])),
      ),
    );
    expect(find.text('No WhatsApp statuses found'), findsOneWidget);
  });

  testWidgets('explains that iOS is not supported', (tester) async {
    final services = TestServices();
    services.permission.checkResult = StorageAccess.unsupported;
    await _openWhatsApp(tester, services);
    expect(find.text('Not available on this device'), findsOneWidget);
  });

  testWidgets('shows read errors with a retry button', (tester) async {
    final service = FakeWhatsAppStatusService(
        error: const StorageException('Could not read WhatsApp statuses'));
    await _openWhatsApp(tester, TestServices(whatsApp: service));

    expect(find.text('Could not read WhatsApp statuses'), findsOneWidget);
    service.error = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No statuses yet'), findsOneWidget);
  });

  testWidgets('pull to refresh rescans statuses', (tester) async {
    final services = _withStatuses([fakeStatus('a.mp4')]);
    await _openWhatsApp(tester, services);
    final before = services.whatsApp.scans;

    services.whatsApp.result = StatusScanResult(
        folderFound: true, statuses: [fakeStatus('new.mp4'), fakeStatus('a.mp4', minutesAgo: 1)]);
    await tester.fling(find.text('Recent statuses'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(services.whatsApp.scans, greaterThan(before));
    expect(find.byKey(const Key('save-new.mp4')), findsOneWidget);
  });

  testWidgets('empty saved collection shows a hint', (tester) async {
    await _openWhatsApp(tester, TestServices());
    await tester.tap(find.byKey(WhatsAppTab.savedSegmentKey));
    await tester.pumpAndSettle();
    expect(find.text('No saved statuses yet'), findsOneWidget);
  });
}

void thumbnailTests() {
  testWidgets('status tiles show a video frame as thumbnail', (tester) async {
    final services = _withStatuses([fakeStatus('a.mp4'), fakeStatus('b.mp4')]);
    await _openWhatsApp(tester, services);

    expect(services.thumbnails.requested,
        containsAll(['/fake/statuses/a.mp4', '/fake/statuses/b.mp4']));
    expect(find.byKey(const Key('video-thumbnail-image')), findsNWidgets(2));
  });

  testWidgets('falls back to the placeholder when no frame is available', (tester) async {
    final services = _withStatuses([fakeStatus('a.mp4')])..thumbnails.available = false;
    await _openWhatsApp(tester, services);

    expect(find.byKey(const Key('video-thumbnail-image')), findsNothing);
    expect(find.byKey(const Key('save-a.mp4')), findsOneWidget);
  });

  testWidgets('saved statuses get a Saved badge', (tester) async {
    final services = _withStatuses([fakeStatus('a.mp4'), fakeStatus('b.mp4')]);
    await _openWhatsApp(tester, services);
    expect(find.text('Saved').hitTestable(), findsOneWidget, reason: 'only the segment');

    await tester.tap(find.byKey(const Key('save-a.mp4')));
    await tester.pumpAndSettle();

    // Segment label + badge on the saved tile.
    expect(find.text('Saved'), findsNWidgets(2));
  });
}

void photoAndLiveTests() {
  testWidgets('photo statuses are listed with the image as preview', (tester) async {
    await _openWhatsApp(tester, _withStatuses([fakeStatus('pic.jpg'), fakeStatus('clip.mp4')]));

    expect(find.byKey(const Key('photo-thumbnail-image')), findsOneWidget);
    expect(find.textContaining('Photo •'), findsOneWidget);
    expect(find.textContaining('Video •'), findsOneWidget);
    expect(find.byKey(const Key('save-pic.jpg')), findsOneWidget);
  });

  testWidgets('filter chips switch between all, videos and photos', (tester) async {
    await _openWhatsApp(tester,
        _withStatuses([fakeStatus('pic.jpg'), fakeStatus('a.mp4'), fakeStatus('b.mp4')]));

    expect(find.text('All (3)'), findsOneWidget);
    expect(find.text('Videos (2)'), findsOneWidget);
    expect(find.text('Photos (1)'), findsOneWidget);

    await tester.tap(find.byKey(WhatsAppTab.filterKey(StatusFilter.photos)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('save-pic.jpg')), findsOneWidget);
    expect(find.byKey(const Key('save-a.mp4')), findsNothing);

    await tester.tap(find.byKey(WhatsAppTab.filterKey(StatusFilter.videos)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('save-pic.jpg')), findsNothing);
    expect(find.byKey(const Key('save-b.mp4')), findsOneWidget);
  });

  testWidgets('an empty filter explains itself', (tester) async {
    await _openWhatsApp(tester, _withStatuses([fakeStatus('a.mp4')]));
    await tester.tap(find.byKey(WhatsAppTab.filterKey(StatusFilter.photos)));
    await tester.pumpAndSettle();
    expect(find.text('No photo statuses'), findsOneWidget);
  });

  testWidgets('tapping a photo opens the photo viewer', (tester) async {
    await _openWhatsApp(tester, _withStatuses([fakeStatus('pic.jpg')]));
    await tester.tap(find.textContaining('Photo •'));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewerPage), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('saving a photo status adds it to the Saved collection', (tester) async {
    final services = _withStatuses([fakeStatus('pic.jpg')]);
    await _openWhatsApp(tester, services);

    await tester.tap(find.byKey(const Key('save-pic.jpg')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(WhatsAppTab.savedSegmentKey));
    await tester.pumpAndSettle();

    expect(services.library.items(MediaSource.whatsapp).single.kind, MediaKind.photo);
    expect(find.textContaining('Photo •'), findsOneWidget);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('View'), findsOneWidget, reason: 'photos are viewed, not played');
  });

  testWidgets('a status watched in WhatsApp appears on screen by itself, marked New',
      (tester) async {
    final services = _withStatuses([fakeStatus('old.mp4', minutesAgo: 30)]);
    await _openWhatsApp(tester, services);
    expect(find.byKey(const Key('save-new.mp4')), findsNothing);

    // WhatsApp writes the status file; the folder watcher reports it.
    services.whatsApp.result = StatusScanResult(
        folderFound: true, statuses: [fakeStatus('new.mp4'), fakeStatus('old.mp4', minutesAgo: 30)]);
    services.whatsApp.emitChange();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('save-new.mp4')), findsOneWidget);
    expect(find.text('New'), findsOneWidget);
  });

  testWidgets('also appears through the periodic re-scan (no watcher events)', (tester) async {
    final services = _withStatuses([fakeStatus('old.mp4', minutesAgo: 30)]);
    await _openWhatsApp(tester, services);

    services.whatsApp.result = StatusScanResult(
        folderFound: true, statuses: [fakeStatus('new.mp4'), fakeStatus('old.mp4', minutesAgo: 30)]);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('save-new.mp4')), findsOneWidget);
  });

  testWidgets('returning to the app rescans immediately', (tester) async {
    final services = _withStatuses([fakeStatus('old.mp4')]);
    await _openWhatsApp(tester, services);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    services.whatsApp.result = StatusScanResult(
        folderFound: true, statuses: [fakeStatus('watched.mp4'), fakeStatus('old.mp4')]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('save-watched.mp4')), findsOneWidget);
  });

  testWidgets('no background scanning while the Instagram tab is shown', (tester) async {
    final services = _withStatuses([fakeStatus('old.mp4')]);
    await _openWhatsApp(tester, services);
    await tester.tap(find.byKey(HomePage.instagramTabKey));
    await tester.pumpAndSettle();
    final scans = services.whatsApp.scans;

    await tester.pump(const Duration(seconds: 20));
    services.whatsApp.emitChange();
    await tester.pump(const Duration(seconds: 1));

    expect(services.whatsApp.scans, scans);
  });
}
