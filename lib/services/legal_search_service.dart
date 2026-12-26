import 'dart:convert';
import 'package:flutter/services.dart';

class LegalSearchResult {
  const LegalSearchResult({required this.title, required this.detail, required this.status, required this.source});
  final String title, detail, status, source;
}

class LegalSearchService {
  LegalSearchService._();
  static final instance = LegalSearchService._();
  Map<String, dynamic>? _laws;
  Map<String, dynamic>? _standards;

  static String normalize(String value) {
    var s = value.replaceAll('ي', 'ی').replaceAll('ى', 'ی').replaceAll('ك', 'ک')
      .replaceAll('\u200c', ' ').replaceAll('\u200f', '').replaceAll('\u200e', '')
      .replaceAllMapped(RegExp(r'[٠-٩]'), (m) => String.fromCharCode(m.group(0)!.codeUnitAt(0) - 0x0660 + 0x30))
      .replaceAllMapped(RegExp(r'[۰-۹]'), (m) => String.fromCharCode(m.group(0)!.codeUnitAt(0) - 0x06F0 + 0x30));
    return s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  Future<void> _load() async {
    if (_laws != null) return;
    _laws = jsonDecode(await rootBundle.loadString('assets/knowledge/legal_sources_fa.json')) as Map<String, dynamic>;
    _standards = jsonDecode(await rootBundle.loadString('assets/knowledge/accounting_standards_fa.json')) as Map<String, dynamic>;
  }

  Future<List<LegalSearchResult>> search(String query, {int limit = 8}) async {
    await _load();
    final q = normalize(query);
    if (q.isEmpty) return const [];
    final out = <LegalSearchResult>[];
    for (final item in (_laws!['priority_laws'] as List<dynamic>? ?? const [])) {
      final law = item as Map<String, dynamic>;
      final fields = <String>[law['title_fa']?.toString() ?? '', law['id']?.toString() ?? '',
        law['update_note_fa']?.toString() ?? '',
        ...((law['scope_fa'] as List<dynamic>? ?? const []).map((e) => e.toString())),
        ...((law['related_sources'] as List<dynamic>? ?? const []).map((e) => e.toString()))];
      if (fields.any((f) => normalize(f).contains(q))) {
        out.add(LegalSearchResult(title: law['title_fa']?.toString() ?? 'قانون',
          detail: (law['scope_fa'] as List<dynamic>? ?? const []).join('، '),
          status: 'فقط فراداده؛ متن رسمی مواد و اعتبار جاری در بسته تأیید نشده',
          source: law['official_source']?.toString() ?? ''));
      }
    }
    for (final item in (_standards!['references'] as List<dynamic>? ?? const [])) {
      final ref = item as Map<String, dynamic>;
      final fields = [ref['code'], ref['title_fa'], ref['summary_fa']].whereType<Object>().join(' ');
      if (normalize(fields).contains(q)) {
        out.add(LegalSearchResult(title: '${ref['code']} · ${ref['title_fa']}',
          detail: ref['summary_fa']?.toString() ?? '',
          status: 'خلاصه آموزشی؛ متن رسمی و وضعیت لازم‌الاجرا باید بررسی شود',
          source: 'https://audit.org.ir/'));
      }
    }
    return out.take(limit).toList();
  }

  Future<String> contextFor(String query) async {
    final normalized = normalize(query);
    const legalTerms = ['قانون', 'ماده', 'تبصره', 'مالیات', 'بیمه', 'تامین اجتماعی', 'تأمین اجتماعی', 'حقوق', 'کار', 'لایحه', 'استاندارد', 'حسابداری', 'اظهارنامه', 'جریمه', 'سامانه مودیان', 'سامانه مؤدیان'];
    if (!legalTerms.any((term) => normalized.contains(normalize(term)))) return '';
    final results = await search(query);
    if (results.isEmpty) return 'برای پرسش «$query» در بسته محلی، متن ماده یا سند قابل استناد پیدا نشد. ماده، شماره، نرخ یا مهلت قانونی را حدس نزن؛ از کاربر سند/منبع بخواه یا وضعیت را نیازمند بررسی رسمی اعلام کن.';
    return results.map((r) => '- ${r.title}\n  موضوع: ${r.detail}\n  وضعیت: ${r.status}\n  منبع: ${r.source}').join('\n');
  }
}
