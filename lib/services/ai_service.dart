import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// Optional user-configured OpenAI connection. No key is bundled in the app.
class AiService {
  AiService._();
  static final instance = AiService._();
  static const _storage = FlutterSecureStorage();
  static const _keyName = 'moein_openai_api_key';

  Future<void> saveApiKey(String key) async {
    final normalized = key.trim();
    if (normalized.isEmpty) throw Exception('کلید API خالی است.');
    await _storage.write(key: _keyName, value: normalized);
    final saved = await _storage.read(key: _keyName);
    if (saved != normalized) {
      throw Exception('ذخیره کلید در فضای امن گوشی تأیید نشد.');
    }
  }

  /// Checks that the stored credential is accepted by the API provider.
  Future<void> testConnection() async {
    final key = (await _storage.read(key: _keyName))?.trim();
    if (key == null || key.isEmpty) {
      throw Exception('کلید API در فضای امن گوشی پیدا نشد؛ آن را دوباره ذخیره کن.');
    }
    final response = await http.get(
      Uri.parse('https://api.openai.com/v1/models'),
      headers: {'Authorization': 'Bearer $key'},
    ).timeout(const Duration(seconds: 30));
    if (response.statusCode == 401) {
      throw Exception('کلید API معتبر نیست یا لغو شده است.');
    }
    if (response.statusCode == 403) {
      throw Exception('کلید ذخیره شده است، اما دسترسی حساب به API کافی نیست.');
    }
    if (response.statusCode == 429) {
      throw Exception('سرویس محدودیت درخواست یا اعتبار حساب اعلام کرد؛ وضعیت حساب API را بررسی کن.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('آزمایش اتصال ناموفق بود. کد HTTP: ${response.statusCode}');
    }
  }

  Future<void> clearApiKey() async => _storage.delete(key: _keyName);

  Future<bool> isConfigured() async =>
      (await _storage.read(key: _keyName))?.isNotEmpty ?? false;

  String _serviceError(http.Response response) {
    String? code;
    String? type;
    String? message;

    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final error = body['error'];
      if (error is Map<String, dynamic>) {
        code = error['code']?.toString();
        type = error['type']?.toString();
        message = error['message']?.toString();
      }
    } catch (_) {
      // Ignore non-JSON error bodies and use the HTTP status below.
    }

    final detail = [type, code].where((v) => v != null && v.isNotEmpty).join(' / ');
    final suffix = detail.isEmpty ? '' : ' کد تشخیصی: $detail.';
    switch (response.statusCode) {
      case 401:
        return 'کلید API معتبر نیست یا دسترسی آن تأیید نمی‌شود. کلید واردشده را در پنل ارائه‌دهنده بررسی کن.$suffix';
      case 403:
        return 'حساب یا کلید API اجازه استفاده از این سرویس یا مدل را ندارد. سطح دسترسی و تنظیمات پروژه را بررسی کن.$suffix';
      case 404:
        return 'مدل یا نشانی سرویس پیدا نشد. تنظیمات مدل API باید بررسی شود.$suffix';
      case 429:
        if (code == 'insufficient_quota' ||
            type == 'insufficient_quota' ||
            (message?.toLowerCase().contains('quota') ?? false) ||
            (message?.toLowerCase().contains('billing') ?? false)) {
          return 'سهمیه یا اعتبار مالی API کافی نیست. وضعیت Billing و اعتبار پروژه را در پنل ارائه‌دهنده بررسی کن.$suffix';
        }
        if (code == 'rate_limit_exceeded' || type == 'rate_limit_exceeded') {
          final retryAfter = response.headers['retry-after'];
          final waitText = retryAfter == null ? '' : ' زمان انتظار اعلام‌شده: $retryAfter ثانیه.';
          return 'تعداد درخواست‌های API از حد مجاز بیشتر شده است. کمی صبر کن و دوباره امتحان کن.$waitText$suffix';
        }
        return 'سرویس API درخواست را با محدودیت 429 رد کرده است. ممکن است اعتبار حساب یا سقف تعداد درخواست‌ها کافی نباشد؛ جزئیات حساب API را بررسی کن.$suffix';
      default:
        if (response.statusCode >= 500) {
          return 'سرویس هوش مصنوعی موقتاً با اختلال روبه‌رو است. چند دقیقه بعد دوباره تلاش کن. کد HTTP: ${response.statusCode}.';
        }
        return 'درخواست هوش مصنوعی ناموفق بود. کد HTTP: ${response.statusCode}.$suffix';
    }
  }

  Future<String> _systemPrompt({String legalContext = ''}) async {
    const fallback = 'تو MOEIN، دستیار شخصی فارسی کاربر هستی. دقیق، صادق، مستند و اجرایی پاسخ بده؛ واقعیت، فرض و پیشنهاد را جدا کن؛ ریسک‌ها را روشن بگو؛ ماده قانونی، نرخ یا مهلت را جعل نکن؛ در امور حقوقی و مالیاتی منبع رسمی و تاریخ اعتبار را مطالبه کن؛ اطلاعات محرمانه را افشا نکن.';
    try {
      final rules = await rootBundle.loadString('assets/knowledge/assistant_rules_fa.md');
      final sources = await rootBundle.loadString('assets/knowledge/legal_sources_fa.json');
      return '$fallback\n\n--- منشور رفتاری بارگذاری‌شده ---\n$rules\n\n--- فهرست اولیه منابع رسمی (صرفاً راهنمای جست‌وجو؛ نه متن قوانین) ---\n$sources\n\n--- نتایج جست‌وجوی محلی مرتبط ---\n$legalContext';
    } catch (_) {
      return legalContext.isEmpty ? fallback : '$fallback\\n\\n--- نتایج جست‌وجوی محلی مرتبط ---\\n$legalContext';
    }
  }

  Future<String> reply(List<Map<String, String>> history, {String legalContext = ''}) async {
    final key = (await _storage.read(key: _keyName))?.trim();
    if (key == null || key.isEmpty) {
      return 'اتصال هوش مصنوعی هنوز تنظیم نشده است. از بخش تنظیمات، کلید API خودت را وارد کن؛ بدون کلید نیز امکانات محلی معین فعال می‌مانند.';
    }

    final response = await http
        .post(
          Uri.parse('https://api.openai.com/v1/chat/completions'),
          headers: {
            'Authorization': 'Bearer $key',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': 'gpt-4o-mini',
            'messages': [
              {
                'role': 'system',
                'content': await _systemPrompt(legalContext: legalContext),
              },
              ...history,
            ],
            'temperature': 0.3,
          }),
        )
        .timeout(const Duration(seconds: 45));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_serviceError(response));
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final choices = data['choices'];
    if (choices is List && choices.isNotEmpty) {
      final message = (choices.first as Map<String, dynamic>)['message'];
      if (message is Map<String, dynamic>) {
        final answer = message['content'];
        if (answer is String && answer.trim().isNotEmpty) return answer.trim();
      }
    }
    throw Exception('پاسخ سرویس دریافت شد، اما متن پاسخ در قالب مورد انتظار نبود.');
  }
}
