import 'package:flutter_test/flutter_test.dart';

import 'package:ottochat/pages/login_page.dart';
import 'package:flutter/material.dart';

void main() {
  testWidgets('login page renders', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tester.pump();
    expect(find.text('OTTOchat'), findsOneWidget);
    expect(find.text('登录'), findsOneWidget);
  });
}
