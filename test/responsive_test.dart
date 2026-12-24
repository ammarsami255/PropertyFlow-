import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/utils/responsive_utils.dart';

void main() {
  group('ResponsiveUtils Breakpoints & Utilities Tests', () {
    testWidgets('Mobile viewport (< 650px) detection', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              expect(ResponsiveUtils.isMobile(context), isTrue);
              expect(ResponsiveUtils.isTablet(context), isFalse);
              expect(ResponsiveUtils.isDesktop(context), isFalse);
              expect(context.isMobile, isTrue);
              expect(context.isTablet, isFalse);
              expect(context.isDesktop, isFalse);
              expect(ResponsiveUtils.getScreenPadding(context).horizontal, 32.0);
              final dialogConstraints = ResponsiveUtils.getDialogConstraints(context, maxWidth: 500);
              expect(dialogConstraints.maxWidth, closeTo(375 * 0.94, 0.01));
              return const SizedBox();
            },
          ),
        ),
      );
    });

    testWidgets('Tablet viewport (650px - 1023px) detection', (tester) async {
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              expect(ResponsiveUtils.isMobile(context), isFalse);
              expect(ResponsiveUtils.isTablet(context), isTrue);
              expect(ResponsiveUtils.isDesktop(context), isFalse);
              expect(context.isMobile, isFalse);
              expect(context.isTablet, isTrue);
              expect(context.isDesktop, isFalse);
              expect(ResponsiveUtils.getScreenPadding(context).horizontal, 40.0);
              return const SizedBox();
            },
          ),
        ),
      );
    });

    testWidgets('Desktop viewport (>= 1024px) detection', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              expect(ResponsiveUtils.isMobile(context), isFalse);
              expect(ResponsiveUtils.isTablet(context), isFalse);
              expect(ResponsiveUtils.isDesktop(context), isTrue);
              expect(context.isMobile, isFalse);
              expect(context.isTablet, isFalse);
              expect(context.isDesktop, isTrue);
              expect(ResponsiveUtils.getScreenPadding(context).horizontal, 48.0);
              final dialogConstraints = ResponsiveUtils.getDialogConstraints(context, maxWidth: 500);
              expect(dialogConstraints.maxWidth, 500.0);
              return const SizedBox();
            },
          ),
        ),
      );
    });
  });
}
