import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Common contract for online and on-device assistant engines.
abstract interface class AiProvider {
  Future<String> reply(List<Map<String, String>> history);
  Future<void> testConnection();
}

/// Optional Gemini provider. The key is entered by the owner and is never
/// embedded in the APK or committed to the repository.
class GeminiApiProvider implements AiProvider {
  GeminiApiProvider._();
  static final instance = GeminiApiProvider._();

  static const _storage = FlutterSecureStorage();
  static const _keyName = 'moein_gemini_api_key';
  static const model = 'gemini-3.8-flash';

  Future<void> saveApiKey(String key) async {
    final normalized = key.trim();
    if (normalized.isEmpty) throw Exception('کلید Gemini خالی است.');
    await _storage.write(key: _keyName, value: normalized);
    final saved = await _storage.read(key: _keyName);
    if (saved != normalized) {
      throw Exception('ذخیره کلید Gemini در فضای امن گوشی تأیید نشد.');
    }
  }

  Future<String?> _apiKey() async {
    final value = (await _storage.read(key: _keyName))?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  Future<String> _systemPrompt() async {
    const fallback = 'تو MOEIN، دستیار شخصی فارسی کاربر هستی. دقیق، صادق، مستند و اجرایی پاسخ بده؛ واقعیت، فرض و پیشنهاد را جدا کن؛ ریسک‌ها را روشن بگو؛ ماده قانونی، نرخ یا مهلت را جعل نکن؛ در امور حقوقی و مالیاتی منبع رسمی و تاریخ اعتبار را مطالبه کن؛ اطلاعات محرمانه را افشا نکن.';
    try {
      final rules = await rootBundle.loadString('assets/knowledge/assistant_rules_fa.md');
      final sources = await rootBundle.loadString('assets/knowledge/legal_sources_fa.json');
      return '$fallback\n\n--- منشور رفتاری بارگذاری‌شده ---\n$rules\n\n--- فهرست اولیه منابع رسمی (صرفاً راهنمای جست‌وجو؛ نه متن قوانین) ---\n$sources';
    } catch (_) {
      return fallback;
    }
  }

  Uri _endpoint() => Uri.parse(
    'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
  );

  String _error(http.Response response) {
    String? message;
    String? status;
    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final error = body['error'];
      if (error is Map<String, dynamic>) {
        message = error['message']?.toString();
        status = error['status']?.toString();
      }
    } catch (_) {}
    final detail = message == null || message.isEmpty ? '' : ' جزئیات: $message';
    switch (response.statusCode) {
      case 400:
        return 'درخواست Gemini پذیرفته نشد؛ مدل یا قالب درخواست را بررسی می‌کنیم.$detail';
      case 401:
        return 'کلید Gemini معتبر نیست یا منقضی شده است. کلید را در AI Studio بررسی کن.$detail';
      case 403:
        return 'حساب یا پروژه Google اجازه استفاده از این مدل را ندارد؛ دسترسی Free Tier و وضعیت پروژه را در AI Studio بررسی کن. ممکن است سهمیه رایگان برای این حساب فعال نباشد.$detail';
      case 404:
        return 'مدل Gemini در دسترس نیست یا شناسه مدل تغییر کرده است.$detail';
      case 429:
        return 'سهمیه یا محدودیت درخواست Gemini پر شده است. بعداً دوباره تلاش کن و سقف مصرف پروژه را در AI Studio ببین.$detail';
      default:
        if (response.statusCode >= 500) {
          return 'سرویس Gemini موقتاً در دسترس نیست. کمی بعد دوباره تلاش کن. کد HTTP: ${response.statusCode}.';
        }
        return 'درخواست Gemini ناموفق بود. کد HTTP: ${response.statusCode} (${status ?? 'نامشخص'}).$detail';
    }
  }

  Future<String> _generate(List<Map<String, String>> history) async {
    final key = await _apiKey();
    if (key == null) {
      throw Exception('کلید Gemini ثبت نشده است.');
    }
    final contents = history.map((entry) {
      final role = entry['role'] == 'assistant' ? 'model' : 'user';
      return {
        'role': role,
        'parts': [{'text': entry['content'] ?? ''}],
      };
    }).toList();

    final response = await http.post(
      _endpoint(),
      headers: {
        'x-goog-api-key': key,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'systemInstruction': {
          'parts': [{'text': await _systemPrompt()}],
        },
        'contents': contents,
        'generationConfig': {
          'temperature': 0.3,
          'maxOutputTokens': 2048,
        },
      }),
    ).timeout(const Duration(seconds: 60));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_error(response));
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = data['candidates'];
    if (candidates is List && candidates.isNotEmpty) {
      final candidate = candidates.first;
      if (candidate is Map<String, dynamic>) {
        final content = candidate['content'];
        if (content is Map<String, dynamic>) {
          final parts = content['parts'];
          if (parts is List) {
            final answer = parts
                .whereType<Map<String, dynamic>>()
                .map((part) => part['text']?.toString() ?? '')
                .where((part) => part.trim().isNotEmpty)
                .join('\n')
                .trim();
            if (answer.isNotEmpty) return answer;
          }
        }
      }
    }
    throw Exception('پاسخ Gemini دریافت شد، اما متن قابل‌خواندن در آن وجود نداشت.');
  }

  @override
  Future<String> reply(List<Map<String, String>> history) => _generate(history);

  @override
  Future<void> testConnection() async {
    final answer = await _generate([
      {'role': 'user', 'content': 'فقط کلمه «آماده» را بنویس.'},
    ]);
    if (answer.isEmpty) throw Exception('پاسخ آزمایشی Gemini خالی بود.');
  }

  Future<void> clearApiKey() async => _storage.delete(key: _keyName);

  Future<bool> isConfigured() async => await _apiKey() != null;
}

/// Predictable offline fallback: local app functions remain usable even when
/// no online model or free-tier quota is available. It does not pretend to be
/// a generative language model.
class LocalAssistantProvider implements AiProvider {
  @override
  Future<String> reply(List<Map<String, String>> history) async {
    final question = history.isEmpty
        ? ''
        : (history.last['content'] ?? '').trim().toLowerCase();

    if (question.isEmpty) {
      return 'حالت محلی معین فعال است. می‌توانی از بخش‌های کارها، صندوقچه، اندیکاتور و قوانین استفاده کنی.';
    }
    if (question.contains('سلام') || question.contains('درود')) {
      return 'سلام، من معین هستم. هسته محلی فعال است و امکانات مدیریتی برنامه بدون کلید و بدون هزینه API کار می‌کنند.';
    }
    if (question.contains('صندوقچه')) {
      return 'برای ثبت و بازیابی یادداشت‌ها و گفت‌وگوهای مورد تأییدت، وارد بخش «صندوقچه» شو. ذخیره گفت‌وگو فقط با اجازه تو انجام می‌شود.';
    }
    if (question.contains('اندیکاتور') || question.contains('نامه')) {
      return 'برای ثبت و جست‌وجوی نامه‌ها با شماره‌گذاری خودکار شمسی، وارد بخش مدیریت و زبانه «اندیکاتور» شو.';
    }
    if (question.contains('کار') || question.contains('وظیفه') || question.contains('یادآور')) {
      return 'برای ثبت، اولویت‌بندی و پیگیری کارها، وارد بخش مدیریت و زبانه «کارهای من» شو.';
    }
    if (question.contains('قانون') || question.contains('لایحه')) {
      return 'منشور رفتاری و فهرست اولیه منابع حقوقی در بخش مدیریت، زبانه «قوانین» قرار دارد. برای تحلیل تخصصی و تنظیم لایحه، موتور هوشمند آنلاین لازم است و باید منبع قانونی معتبر بررسی شود.';
    }
    return 'هسته محلی معین فعال است؛ اما این حالت به‌تنهایی مدل زبانی مولد ندارد و نمی‌تواند به پرسش آزاد پاسخ تخصصی تولید کند. امکانات محلی برنامه بدون هزینه در دسترس‌اند. برای پاسخ آنلاین می‌توانی در تنظیمات، کلید رایگان Gemini را از Google AI Studio وارد کنی؛ دسترسی رایگان و سهمیه به حساب و مدل انتخابی بستگی دارد.';
  }

  @override
  Future<void> testConnection() async {
    throw Exception('موتور محلی به اینترنت یا کلید API نیاز ندارد و اتصال آنلاین برای آن تعریف نشده است.');
  }
}

/// Facade used by the UI. It selects the optional Gemini provider when a key
/// exists, otherwise it safely falls back to local app guidance.
class AiService {
  AiService._();
  static final instance = AiService._();

  final GeminiApiProvider _gemini = GeminiApiProvider.instance;
  final LocalAssistantProvider _local = LocalAssistantProvider();

  Future<void> saveApiKey(String key) => _gemini.saveApiKey(key);
  Future<void> clearApiKey() => _gemini.clearApiKey();
  Future<bool> isConfigured() => _gemini.isConfigured();
  Future<void> testConnection() => _gemini.testConnection();

  Future<String> reply(List<Map<String, String>> history) async {
    if (await _gemini.isConfigured()) return _gemini.reply(history);
    return _local.reply(history);
  }
}
