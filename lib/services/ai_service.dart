import 'package:flutter/foundation.dart';

import 'local_store.dart';

/// Contract for assistant engines. Future on-device language models can be
/// added here without coupling the app UI or local data layer to a vendor.
abstract interface class AiProvider {
  Future<String> reply(List<Map<String, String>> history);
}

/// Deterministic offline assistant for core app workflows.
///
/// This is intentionally not described as a generative LLM: it handles known
/// commands and guides users to local features. Unknown free-form questions
/// receive an honest capability notice instead of fabricated answers.
class LocalAssistantProvider implements AiProvider {
  LocalAssistantProvider({LocalStore? store}) : _store = store ?? LocalStore.instance;

  final LocalStore _store;

  String _normalizeDigits(String value) {
    const fa = '۰۱۲۳۴۵۶۷۸۹';
    const ar = '٠١٢٣٤٥٦٧٨٩';
    var result = value;
    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(fa[i], '$i').replaceAll(ar[i], '$i');
    }
    return result;
  }

  @override
  Future<String> reply(List<Map<String, String>> history) async {
    final raw = history.isEmpty ? '' : (history.last['content'] ?? '').trim();
    final question = raw.toLowerCase();

    if (question.isEmpty) {
      return 'معین در حالت آفلاین فعال است. می‌توانی کارها و نامه‌ها را ثبت و پیگیری کنی یا از صندوقچه استفاده کنی.';
    }

    if (RegExp(r'^(سلام|درود|وقت بخیر)').hasMatch(question)) {
      return 'سلام، من معین هستم. هسته آفلاین فعال است؛ اطلاعات و عملیات اصلی روی همین گوشی انجام می‌شود.';
    }

    final addTask = RegExp(r'^(?:ثبت کار|افزودن کار|کار جدید)\s*[:：-]\s*(.+)$').firstMatch(raw);
    if (addTask != null) {
      final title = addTask.group(1)!.trim();
      if (title.isEmpty) return 'عنوان کار خالی است. نمونه: ثبت کار: پیگیری فاکتورهای خرید';
      final id = await _store.addTask(title);
      return 'کار با موفقیت روی گوشی ثبت شد.\nشماره پیگیری: $id\nعنوان: $title';
    }

    if (question == 'کارهای من' || question.contains('فهرست کارها') || question.contains('نمایش کارها')) {
      final tasks = await _store.getTasks();
      if (tasks.isEmpty) return 'هنوز کاری ثبت نکرده‌ای. برای ثبت کار بنویس: ثبت کار: عنوان کار';
      final open = tasks.where((task) => !task.done).toList();
      final done = tasks.where((task) => task.done).length;
      final lines = open.take(15).map((task) => '• #${task.id} ـ ${task.title}').join('\n');
      return 'کارهای باز: ${open.length} · انجام‌شده: $done\n${lines.isEmpty ? 'همه کارها انجام شده‌اند.' : lines}';
    }

    final doneMatch = RegExp(r'^(?:انجام شد|اتمام کار|تکمیل کار)\s*[:#：-]?\s*(\d+)$').firstMatch(_normalizeDigits(raw));
    if (doneMatch != null) {
      final id = int.parse(doneMatch.group(1)!);
      final tasks = await _store.getTasks();
      if (!tasks.any((task) => task.id == id)) return 'کاری با شماره $id پیدا نشد. برای دیدن شماره‌ها بنویس: کارهای من';
      await _store.setTaskDone(id, true);
      return 'وضعیت کار شماره $id به «انجام‌شده» تغییر کرد.';
    }

    final addLetter = RegExp(r'^(?:ثبت نامه|ثبت اندیکاتور)\s*[:：-]\s*(.+)$').firstMatch(raw);
    if (addLetter != null) {
      final title = addLetter.group(1)!.trim();
      if (title.isEmpty) return 'عنوان نامه خالی است. نمونه: ثبت نامه: پاسخ به درخواست اداره مالیات';
      final id = await _store.addLetter(title: title, category: 'عمومی');
      final letters = await _store.searchLetters('');
      final matches = letters.where((letter) => letter.id == id).toList();
      final created = matches.isEmpty ? null : matches.first;
      return created == null
          ? 'نامه ثبت شد. شناسه داخلی: $id'
          : 'نامه با موفقیت ثبت شد.\nشماره اندیکاتور: ${created.number}\nعنوان: $title';
    }

    if (question.contains('اندیکاتور') || question.contains('نامه')) {
      final letters = await _store.searchLetters('');
      if (letters.isEmpty) return 'دفتر اندیکاتور هنوز نامه‌ای ندارد. برای ثبت بنویس: ثبت نامه: عنوان نامه';
      final lines = letters.take(10).map((letter) => '• ${letter.number} ـ ${letter.title}').join('\n');
      return 'آخرین نامه‌های ثبت‌شده:\n$lines';
    }

    if (question.contains('صندوقچه')) {
      return 'صندوقچه برای ذخیره و بازیابی یادداشت‌ها و گفت‌وگوهای مورد تأیید توست. ذخیره گفت‌وگو فقط پس از تأیید خودت انجام می‌شود.';
    }

    if (question.contains('قانون') || question.contains('لایحه')) {
      return 'بخش «قوانین» منشور رفتاری و فهرست منابع رسمی را به‌صورت آفلاین نگه می‌دارد. این نسخه هنوز مدل زبانی یا پایگاه کامل قوانین ندارد؛ بنابراین متن لایحه یا استناد قانونی را بدون بررسی منبع معتبر تولید نمی‌کند.';
    }

    if (question.contains('یادآور') || question.contains('وظیفه')) {
      return 'برای ثبت یک کار، بنویس: ثبت کار: عنوان کار\nبرای دیدن فهرست بنویس: کارهای من\nبرای انجام‌شده‌کردن یک کار، بنویس: انجام شد: شماره کار';
    }

    return 'معین در حالت کاملاً آفلاین فعال است و برای کارهای ثبت‌شده، صندوقچه و دفتر اندیکاتور به اینترنت یا کلید API نیاز ندارد. این نسخه هنوز مدل زبانی مولد روی گوشی ندارد؛ بنابراین نمی‌خواهم پاسخ تخصصی یا حقوقیِ ساختگی بدهم.\n\nدستورهای قابل استفاده:\n• ثبت کار: عنوان\n• کارهای من\n• انجام شد: شماره کار\n• ثبت نامه: عنوان\n• نمایش اندیکاتور';
  }
}

class AiService {
  AiService._();
  static final AiService instance = AiService._();

  final LocalAssistantProvider _local = LocalAssistantProvider();

  Future<String> reply(List<Map<String, String>> history) => _local.reply(history);

  @visibleForTesting
  LocalAssistantProvider get localProvider => _local;
}
