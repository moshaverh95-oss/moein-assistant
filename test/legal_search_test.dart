import 'package:flutter_test/flutter_test.dart';
import 'package:moein_assistant/services/legal_search_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('normalizes Arabic/Persian characters and digits', () {
    expect(
      LegalSearchService.normalize('كليات ماده ۱۲ ي'),
      'کلیات ماده 12 ی',
    );
  });

  test('normalizes half spaces and punctuation consistently', () {
    expect(
      LegalSearchService.normalize('مالیات‌های مستقیم'),
      'مالیات های مستقیم',
    );
  });

  test('searches law metadata with normalized Persian input', () async {
    final results = await LegalSearchService.instance.search('قانون ماليات‌هاي مستقيم');
    expect(results, isNotEmpty);
    expect(results.first.title, contains('مالیات'));
    expect(results.first.status, contains('متن رسمی مواد'));
  });

  test('searches accounting standards by their reason text', () async {
    final results = await LegalSearchService.instance.search('جریان‌های نقدی');
    expect(results, isNotEmpty);
    expect(results.any((result) => result.title.contains('صورت جریان‌های نقدی')), isTrue);
  });

  test('does not claim that metadata is full legal text', () async {
    final results = await LegalSearchService.instance.search('قانون مالیات بر ارزش افزوده');
    expect(results, isNotEmpty);
    expect(results.first.status, contains('متن رسمی مواد در بسته آفلاین موجود نیست'));
  });
}
