import 'dart:convert';
import 'package:flutter/services.dart';

class LegalSearchResult {
  const LegalSearchResult({
    required this.title,
    required this.detail,
    required this.status,
    required this.source,
  });

  final String title;
  final String detail;
  final String status;
  final String source;
}

class _SearchEntry {
  const _SearchEntry(this.item, this.normalized);
  final Map<String, dynamic> item;
  final String normalized;
}

class LegalSearchService {
  LegalSearchService._();
  static final instance = LegalSearchService._();

  Map<String, dynamic>? _laws;
  Map<String, dynamic>? _standards;
  List<_SearchEntry> _lawIndex = [];
  List<_SearchEntry> _standardIndex = [];
  Future<void>? _loading;

  static String normalize(String value) {
    var s = value
        .replaceAll('ي', 'ی')
        .replaceAll('ى', 'ی')
        .replaceAll('ك', 'ک')
        .replaceAll('ۀ', 'ه')
        .replaceAll('ة', 'ه')
        .replaceAll('\u0640', '')
        .replaceAll('\u200c', ' ')
        .replaceAll('\u200f', '')
        .replaceAll('\u200e', '')
        .replaceAll('\u200b', '')
        .replaceAllMapped(
          RegExp(r'[٠-٩]'),
          (m) => String.fromCharCode(m.group(0)!.codeUnitAt(0) - 0x0660 + 0x30),
        )
        .replaceAllMapped(
          RegExp(r'[۰-۹]'),
          (m) => String.fromCharCode(m.group(0)!.codeUnitAt(0) - 0x06F0 + 0x30),
        )
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
        .toLowerCase();
    s = s.replaceAll(RegExp(r'[^a-z0-9\u0600-\u06ff]+'), ' ');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static bool _matchesNormalized(String normalizedQuery, String haystack) {
    if (normalizedQuery.isEmpty) return false;
    if (haystack.contains(normalizedQuery)) return true;
    final tokens = normalizedQuery.split(' ').where((token) => token.isNotEmpty).toSet();
    if (tokens.isEmpty) return false;
    return tokens.every(haystack.contains);
  }

  static bool _matches(String query, Iterable<Object?> fields) {
    return _matchesNormalized(normalize(query), normalize(fields.whereType<Object>().join(' ')));
  }

  Future<void> _load() {
    if (_laws != null && _standards != null) return Future<void>.value();
    return _loading ??= _loadData();
  }

  Future<void> _loadData() async {
    try {
    final loadedLaws = jsonDecode(
      await rootBundle.loadString('assets/knowledge/legal_sources_fa.json'),
    ) as Map<String, dynamic>;
    final loadedStandards = jsonDecode(
      await rootBundle.loadString('assets/knowledge/accounting_standards_fa.json'),
    ) as Map<String, dynamic>;
    _laws = loadedLaws;
    _standards = loadedStandards;

    final lawDocuments = loadedLaws['documents'] as List<dynamic>? ?? const [];
    _lawIndex = lawDocuments
        .whereType<Map<String, dynamic>>()
        // Never index copied/mirror text as legal authority. Only corpus entries
        // explicitly verified against an official primary source are searchable.
        .where((item) => item['verification'] == 'official_verified' &&
            (item['official_source_url']?.toString().startsWith('https://') ?? false))
        .map((item) => _SearchEntry(
              item,
              normalize([
                item['title_fa'], item['law_id'], item['article_number'],
                item['body_fa'], item['status_fa'],
              ].whereType<Object>().join(' ')),
            ))
        .toList(growable: false);

    final standardReferences = loadedStandards['references'] as List<dynamic>? ?? const [];
    _standardIndex = standardReferences
        .whereType<Map<String, dynamic>>()
        .map((item) => _SearchEntry(
              item,
              normalize([
                item['code'], item['title_fa'], item['summary_fa'],
                item['reason_fa'], item['description_fa'], item['full_text_fa'],
                item['priority'], item['status_fa'],
              ].whereType<Object>().join(' ')),
            ))
        .toList(growable: false);
    } catch (_) {
      _loading = null;
      rethrow;
    }
  }

  Future<List<LegalSearchResult>> search(String query, {int limit = 20}) async {
    await _load();
    final q = normalize(query);
    if (q.isEmpty) return const [];

    final out = <LegalSearchResult>[];
    final lawItems = _laws!['priority_laws'] as List<dynamic>? ?? const [];
    for (final item in lawItems) {
      if (item is! Map<String, dynamic>) continue;
      final fields = <Object?>[
        item['title_fa'],
        item['id'],
        item['update_note_fa'],
        ...(item['scope_fa'] as List<dynamic>? ?? const []),
        ...(item['related_sources'] as List<dynamic>? ?? const []),
      ];
      if (_matches(query, fields)) {
        final lawId = item['id']?.toString() ?? '';
        final articleCount = _lawIndex.where((entry) =>
          entry.item['law_id']?.toString() == lawId
        ).length;
        out.add(LegalSearchResult(
          title: item['title_fa']?.toString() ?? 'قانون',
          detail: (item['scope_fa'] as List<dynamic>? ?? const []).join('، '),
          status: articleCount > 0
              ? 'متن $articleCount ماده/بخش از این سند در بسته آفلاین وارد شده است؛ وضعیت اعتبار مواد را با منبع رسمی تطبیق دهید.'
              : 'فعلاً فقط اطلاعات شناسنامه‌ای این سند در بسته آفلاین موجود است.',
          source: item['official_source']?.toString() ?? '',
        ));
      }
    }

    // Full-text statute articles are imported by tooling/build_offline_legal_corpus.py.
    for (final entry in _lawIndex) {
      final item = entry.item;
      if (_matchesNormalized(q, entry.normalized)) {
        final article = item['article_number']?.toString();
        out.add(LegalSearchResult(
          title: article == null || article.isEmpty
              ? (item['title_fa']?.toString() ?? 'سند قانونی')
              : '${item['title_fa'] ?? 'قانون'} · ماده $article',
          detail: item['body_fa']?.toString() ?? '',
          status: item['status_fa']?.toString() ?? 'وضعیت اعتبار نیازمند تطبیق با منبع رسمی است.',
          source: item['source_url']?.toString() ?? '',
        ));
      }
    }

    for (final entry in _standardIndex) {
      final item = entry.item;
      if (_matchesNormalized(q, entry.normalized)) {
        final detail = item['full_text_fa']?.toString() ??
            item['summary_fa']?.toString() ??
            item['reason_fa']?.toString() ??
            item['description_fa']?.toString() ??
            '';
        out.add(LegalSearchResult(
          title: '${item['code'] ?? 'استاندارد'} · ${item['title_fa'] ?? ''}',
          detail: detail,
          status: item['status_fa']?.toString() ??
              'متن استاندارد از نسخه بازنشر وارد شده؛ وضعیت لازم‌الاجرا بودن باید با سازمان حسابرسی تطبیق شود.',
          source: item['official_source_url']?.toString() ??
              'https://www.audit.org.ir/WFrmCodificatedStandardView.aspx',
        ));
      }
    }

    // Relevance ranking: require every meaningful query token to occur in the
    // title or content, then strongly prefer title/phrase/article-number hits.
    int score(LegalSearchResult result) {
      final title = normalize(result.title);
      final detail = normalize(result.detail);
      final all = '$title $detail';
      if (q.isEmpty || !q.split(' ').every((token) => all.contains(token))) return -1;
      var value = title.contains(q) ? 1000 : 0;
      for (final token in q.split(' ').where((t) => t.length > 1)) {
        if (title.contains(token)) value += 20;
        else if (detail.contains(token)) value += 3;
      }
      if (detail.contains(q)) value += 80;
      return value;
    }
    final ranked = out.map((item) => (item: item, score: score(item)))
        .where((item) => item.score >= 0).toList()
      ..sort((a, b) => b.score.compareTo(a.score));
    return ranked.take(limit).map((item) => item.item).toList();
  }

  Future<String> contextFor(String query) async {
    final normalized = normalize(query);
    const legalTerms = [
      'قانون', 'ماده', 'تبصره', 'مالیات', 'بیمه', 'تامین اجتماعی',
      'تأمین اجتماعی', 'حقوق', 'کار', 'لایحه', 'استاندارد',
      'حسابداری', 'اظهارنامه', 'جریمه', 'سامانه مودیان',
      'سامانه مؤدیان',
    ];
    if (!legalTerms.any((term) => normalized.contains(normalize(term)))) {
      return '';
    }

    final results = await search(query);
    if (results.isEmpty) {
      return 'برای پرسش «$query» در بسته محلی، متن قابل استناد پیدا نشد. ماده، شماره، نرخ یا مهلت قانونی را حدس نزن؛ از کاربر سند/منبع بخواه یا وضعیت را نیازمند بررسی رسمی اعلام کن.';
    }
    return results
        .map((r) => '- ${r.title}\n  موضوع/متن: ${r.detail}\n  وضعیت: ${r.status}\n  منبع: ${r.source}')
        .join('\n');
  }
}
