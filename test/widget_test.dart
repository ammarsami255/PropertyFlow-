import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/app_constants.dart';
import 'package:propertflow/core/theme/app_theme.dart';

void main() {
  test('App theme and constants smoke test', () {
    expect(AppConstants.currency, 'ج.م');
    expect(AppConstants.allStatuses.length, 6);
    expect(AppTheme.primaryColor.toARGB32(), isNotNull);
  });
}
