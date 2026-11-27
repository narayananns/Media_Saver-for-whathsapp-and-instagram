import 'package:flutter/widgets.dart';

/// Removes focus from the focused text field, which also hides the keyboard.
///
/// Uses [UnfocusDisposition.scope] (the default), which clears the scope's
/// focus history so the field is not re-focused later by route changes.
void dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

/// App-wide "tap outside to close the keyboard".
///
/// On Android and iOS Flutter keeps a text field focused when the user
/// touches elsewhere (only desktop unfocuses by default). This overrides
/// that default for every text field below it: any touch outside the field
/// (empty space, buttons, tabs, lists, or the start of a scroll) unfocuses
/// it and hides the keyboard. Touches inside the field, including its
/// prefix/suffix buttons such as "Paste", keep the focus.
class DismissKeyboardOnTapOutside extends StatelessWidget {
  const DismissKeyboardOnTapOutside({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Actions(
      actions: <Type, Action<Intent>>{
        EditableTextTapOutsideIntent: CallbackAction<EditableTextTapOutsideIntent>(
          onInvoke: (intent) {
            intent.focusNode.unfocus();
            return null;
          },
        ),
      },
      child: child,
    );
  }
}

/// Closes the keyboard whenever a new route (screen, dialog, menu, sheet)
/// is pushed.
///
/// Without this, the covered screen remembers its focused text field and
/// Flutter re-focuses it when the route is popped, so the keyboard pops up
/// again, e.g. after returning from the full-screen video player.
class KeyboardDismissObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // Only relevant when a route is covered, not for the first route.
    if (previousRoute != null) dismissKeyboard();
  }
}
