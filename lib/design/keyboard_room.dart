import 'package:flutter/widgets.dart';

/// Lets pages make room for the keyboard only while a text field is in use.
/// The phone reports the keyboard as open until it has slid away, and a page coming back meanwhile would be cut short.
class KeyboardRoom extends StatelessWidget {
  const KeyboardRoom({super.key, required this.child});
  final Widget child;

  static bool get _typing {
    final at = FocusManager.instance.primaryFocus?.context;
    return at != null && at.mounted && at.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: FocusManager.instance,
    builder: (context, child) {
      final media = MediaQuery.of(context);
      return MediaQuery(
        data: _typing ? media : media.copyWith(viewInsets: EdgeInsets.zero, padding: media.viewPadding),
        child: child!,
      );
    },
    child: child,
  );
}
