import 'package:flutter_test/flutter_test.dart';
import 'package:moein_assistant/services/ai_service.dart';

void main() {
  group('LocalAssistantProvider', () {
    final provider = LocalAssistantProvider();

    test('greets in Persian without an API key', () async {
      final answer = await provider.reply([
        {'role': 'user', 'content': 'سلام معین'},
      ]);
      expect(answer, contains('هسته محلی فعال است'));
    });

    test('guides the user to task management locally', () async {
      final answer = await provider.reply([
        {'role': 'user', 'content': 'چطور کارهای من را ثبت کنم؟'},
      ]);
      expect(answer, contains('کارهای من'));
    });

    test('explains that free-form generation needs an online model', () async {
      final answer = await provider.reply([
        {'role': 'user', 'content': 'برای من یک تحلیل اقتصادی بنویس'},
      ]);
      expect(answer, contains('مدل زبانی مولد ندارد'));
    });
  });
}
