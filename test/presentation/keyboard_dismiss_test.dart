import 'package:flutter_app_template/src/presentation/keyboard_dismiss.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a touch outside the field hides the keyboard on a phone', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => withKeyboardDismiss(child!),
        home: Scaffold(
          body: Column(
            children: [
              TextField(focusNode: focus),
              const SizedBox(height: 200, child: Text('outside')),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focus.hasFocus, isTrue);

    await tester.tapAt(tester.getCenter(find.text('outside')));
    await tester.pump();
    expect(focus.hasFocus, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
