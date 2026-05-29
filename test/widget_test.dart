import 'package:flutter_test/flutter_test.dart';

import 'package:followfocus/app.dart';

void main() {
  testWidgets('App renders home screen', (WidgetTester tester) async {
    await tester.pumpWidget(const FollowFocusApp());

    // Verify the home screen shows the app name
    expect(find.text('FollowFocus'), findsOneWidget);
  });
}
