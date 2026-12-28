import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:leadtrace/widgets/privacy_agreement_dialog.dart';

void main() {
  testWidgets('privacy dialog shows the package version', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'LeadTrace',
      packageName: 'leadtrace',
      version: '1.0.1',
      buildNumber: '2',
      buildSignature: '',
    );
    await tester.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showPrivacyAgreementDialog(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.textContaining('v1.0.1 •'), findsOneWidget);
  });
}
