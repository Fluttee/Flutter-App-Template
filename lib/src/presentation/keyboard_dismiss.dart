import 'package:material_ui/material_ui.dart';

/// Hides the keyboard when a touch lands outside the focused text field.
///
/// Flutter drops the focus on such a tap only for a mouse or on the
/// desktop: on a phone the keyboard stays up, and a multi-line field has no
/// key that closes it. A tap on the field itself, its suffix button, its
/// toolbar or its selection handles is not outside ([TextFieldTapRegion]),
/// so it keeps the keyboard. A field with an `onTapOutside` of its own keeps
/// that.
Widget withKeyboardDismiss(Widget child) =>
    Actions(actions: _actions, child: child);

final Map<Type, Action<Intent>> _actions = {
  EditableTextTapOutsideIntent: _UnfocusOnTapOutside(),
};

class _UnfocusOnTapOutside extends ContextAction<EditableTextTapOutsideIntent> {
  @override
  void invoke(EditableTextTapOutsideIntent intent, [BuildContext? context]) {
    intent.focusNode.unfocus();
  }
}
