import 'package:flutter_test/flutter_test.dart';
import 'package:moein_assistant/services/legal_search_service.dart';

void main() {
  test('normalizes Arabic/Persian characters and digits', () {
    expect(LegalSearchService.normalize('كليات ماده ۱۲ ي'), 'کلیات ماده 12 ی');
  });

  test('normalizes half spaces consistently', () {
    expect(LegalSearchService.normalize('مالیات‌های مستقیم'), 'مالیات های مستقیم');
  });
}
