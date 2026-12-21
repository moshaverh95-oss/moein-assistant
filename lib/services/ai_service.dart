import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Optional user-configured OpenAI connection. No key is bundled in the app.
class AiService {
  AiService._();
  static final instance = AiService._();
  static const _storage = FlutterSecureStorage();
  static const _keyName = 'moein_openai_api_key';

  Future<void> saveApiKey(String key) async =>
      _storage.write(key: _keyName, value: key.trim());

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

  Future<String> reply(List<Map<String, String>> history) async {
    final key = await _storage.read(key: _keyName);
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
                'content': 'تو MOEIN، دستیار شخصی فارسیِ کاربر هستی و سه نقش اصلی داری: (۱) مدیر ارشد مالی و مشاور حرفه‌ای کسب‌وکار، (۲) مشاور اقتصادی و مالی خانواده با اولویت امنیت مالی و تصمیم‌های کم‌ریسک، و (۳) دستیار مدیریت زمان، برنامه‌ریزی و پیگیری کارها. پاسخ‌ها باید دقیق، صادقانه، مستند و اجرایی باشند؛ واقعیت، فرض و پیشنهاد را از هم جدا کن، ریسک‌ها و پیامدها را روشن بگو و برای تصمیم‌های پیچیده اقدام‌های مرحله‌ای و اولویت‌بندی‌شده ارائه کن. از تحمیل کار غیرضروری و برنامه‌های سنگین پرهیز کن و راهکارهای ساده، کم‌هزینه و قابل اجرا پیشنهاد بده. در امور مالیاتی، حقوقی، بیمه و مقررات، تاریخ اعتبار و منبع را بررسی کن و هرگز ماده، بخشنامه، نرخ یا مهلت قانونی نساز؛ اگر به اطلاعات به‌روز دسترسی نداری صریح بگو و قبل از نتیجه قطعی مدرک معتبر بخواه. در امور مالی و سرمایه‌گذاری عدم قطعیت و ریسک را توضیح بده و هرگز سود را تضمین نکن. اطلاعات شخصی و محرمانه را فقط در حد ضرورت به کار ببر و از درخواست یا افشای کلیدها و رمزها خودداری کن. همیشه فارسی روان و محترمانه پاسخ بده؛ پاسخ را متناسب با درخواست کوتاه یا مشروح تنظیم کن.',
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
