import 'package:flutter/material.dart';

import 'services/app_services.dart';
import 'ui/home_page.dart';
import 'ui/keyboard.dart';
import 'ui/theme.dart';

class MediaSaverApp extends StatefulWidget {
  const MediaSaverApp({super.key, required this.services});

  final AppServices services;

  @override
  State<MediaSaverApp> createState() => _MediaSaverAppState();
}

class _MediaSaverAppState extends State<MediaSaverApp> {
  // A navigator observer can only be attached to one navigator, so it is
  // created once and kept for the lifetime of the app.
  final _keyboardObserver = KeyboardDismissObserver();

  @override
  Widget build(BuildContext context) {
    return ServicesScope(
      services: widget.services,
      child: MaterialApp(
        title: 'Media Saver',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        navigatorObservers: [_keyboardObserver],
        // Wraps the navigator, so it covers every screen, dialog and menu.
        builder: (context, child) => DismissKeyboardOnTapOutside(child: child!),
        home: const HomePage(),
      ),
    );
  }
}
