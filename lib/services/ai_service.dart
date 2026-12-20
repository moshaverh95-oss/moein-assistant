import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Optional user-configured OpenAI connection. No key is bundled in the app.
class AiService {
  AiService._();
  static final instance = AiService._();
  static const _storage = FlutterSecureStorage();
  static const _keyName = 'moein_openai_api_key';

  Future<void> saveApiKey(String key) async => _storage.write(key: _keyName, value: key.trim());
  Future<void> clearApiKey() async => _storage.delete(key: _keyName);
  Future<bool> isConfigured() async => (await _storage.read(key: _keyName))?.isNotEmpty ?? false;

  Future<String> reply(List<Map<String, String>> history) async {
    final key = await _storage.read(key: _keyName);
    if (key == null || key.isEmpty) return 'اتصال هوش مصنوعی هنوز تنظیم نشده است. از بخش تنظیمات، کلید API خودت را وارد کن؛ بدون کلید نیز امکانات محلی معین فعال می‌مانند.';
    final response = await http.post(Uri.parse('https://api.openai.com/v1/chat/completions'),
      headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json'},
      body: jsonEncode({'model': 'gpt-4o-mini', 'messages': [
        {'role': 'system', 'content': 'تو MOEIN، دستیار فارسی دقیق و واقع‌بین هستی. پاسخ را فارسی بده. در امور حقوقی و مالیاتی منبع و تاریخ اعتبار را مطالبه کن و هرگز ماده یا بخشنامه ساختگی نساز. اطلاعات نامعلوم را صریح اعلام کن.'},
        ...history,
      ], 'temperature': 0.3})).timeout(const Duration(seconds: 45));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('خطای سرویس هوش مصنوعی (${response.statusCode}). کلید، اعتبار حساب و اتصال اینترنت را بررسی کن.');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return ((data['choices'] as List).first as Map)['message']['content'] as String? ?? 'پاسخی دریافت نشد.';
  }
}
