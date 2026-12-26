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


  test('returns full offline article text by article number', () async {
    final results = await LegalSearchService.instance.search('ماده ۱۴۷');
    expect(results, isNotEmpty);
    expect(
      results.any((result) =>
        result.title.contains('ماده 147') && result.detail.length > 100),
      isTrue,
    );
  });

  test('full-text documents retain a source reference', () async {
    final results = await LegalSearchService.instance.search('هزینه های قابل قبول');
    expect(results, isNotEmpty);
    expect(results.any((result) => result.source.startsWith('http')), isTrue);
  });


  test('returns full text of selected accounting standard 8', () async {
    final results = await LegalSearchService.instance.search('استاندارد ۸ موجودی مواد و کالا');
    expect(results, isNotEmpty);
    expect(
      results.any((result) =>
        result.title.contains('استاندارد 8') && result.detail.length > 1000),
      isTrue,
    );
  });

  test('recognizes current revenue and lease standards 43 and 44', () async {
    final revenue = await LegalSearchService.instance.search('استاندارد ۴۳ قرارداد با مشتریان');
    final leases = await LegalSearchService.instance.search('استاندارد ۴۴ اجاره ها');
    expect(revenue.any((r) => r.title.contains('استاندارد 43') && r.detail.length > 1000), isTrue);
    expect(leases.any((r) => r.title.contains('استاندارد 44') && r.detail.length > 1000), isTrue);
  });

  test('does not claim that metadata is full legal text', () async {
    final results = await LegalSearchService.instance.search('قانون مالیات بر ارزش افزوده');
    expect(results, isNotEmpty);
    expect(results.first.status, contains('متن رسمی مواد در بسته آفلاین موجود نیست'));
  });
}
