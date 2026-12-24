import 'package:flutter/material.dart';

/// Central responsive breakpoints and layout helpers for PropertyFlow CRM.
/// Breakpoints:
/// - Mobile: < 650px
/// - Tablet: 650px .. 1024px
/// - Desktop: >= 1024px
class ResponsiveUtils {
  static const double mobileBreakpoint = 650;
  static const double tabletBreakpoint = 1024;

  static bool isMobile(BuildContext context) =>
      MediaQuery.sizeOf(context).width < mobileBreakpoint;

  static bool isTablet(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return width >= mobileBreakpoint && width < tabletBreakpoint;
  }

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tabletBreakpoint;

  static double screenWidth(BuildContext context) =>
      MediaQuery.sizeOf(context).width;

  static double screenHeight(BuildContext context) =>
      MediaQuery.sizeOf(context).height;

  /// Responsive content padding based on screen size
  static EdgeInsets getScreenPadding(BuildContext context) {
    if (isMobile(context)) {
      return const EdgeInsets.symmetric(horizontal: 16, vertical: 16);
    } else if (isTablet(context)) {
      return const EdgeInsets.symmetric(horizontal: 20, vertical: 20);
    } else {
      return const EdgeInsets.symmetric(horizontal: 24, vertical: 24);
    }
  }

  /// Responsive dialog constraints
  static BoxConstraints getDialogConstraints(BuildContext context, {double maxWidth = 560}) {
    final width = screenWidth(context);
    final height = screenHeight(context);
    return BoxConstraints(
      maxWidth: width < maxWidth ? width * 0.94 : maxWidth,
      maxHeight: height * 0.88,
    );
  }
}

extension ResponsiveContext on BuildContext {
  bool get isMobile => ResponsiveUtils.isMobile(this);
  bool get isTablet => ResponsiveUtils.isTablet(this);
  bool get isDesktop => ResponsiveUtils.isDesktop(this);
  EdgeInsets get screenPadding => ResponsiveUtils.getScreenPadding(this);
  double get screenWidth => ResponsiveUtils.screenWidth(this);
  double get screenHeight => ResponsiveUtils.screenHeight(this);
}
