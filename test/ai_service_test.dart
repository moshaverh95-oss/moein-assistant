import 'package:flutter_test/flutter_test.dart';
import 'package:moein_assistant/services/ai_service.dart';

void main() {
  group('LocalAssistantProvider', () {
    final provider = LocalAssistantProvider();

    test('greets in Persian without an API or network', () async {
      final answer = await provider.reply([
        {'role': 'user', 'content': 'سلام معین'},
      ]);
      expect(answer, contains('هسته آفلاین فعال است'));
    });

    test('shows local commands instead of pretending to generate an answer', () async {
      final answer = await provider.reply([
        {'role': 'user', 'content': 'برای من یک تحلیل اقتصادی بنویس'},
      ]);
      expect(answer, contains('مدل زبانی مولد'));
      expect(answer, contains('ثبت کار: عنوان'));
    });

    test('explains how to mark a task done', () async {
      final answer = await provider.reply([
        {'role': 'user', 'content': 'چطور یادآور ثبت کنم؟'},
      ]);
      expect(answer, contains('انجام شد: شماره کار'));
    });
  });
}
