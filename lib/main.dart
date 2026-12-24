import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' as intl;
import 'package:shamsi_date/shamsi_date.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'services/ai_service.dart';
import 'services/local_store.dart';
import 'services/persian_tts_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalStore.instance.initialize();
  runApp(const MoeinApp());
}

class MoeinApp extends StatelessWidget {
  const MoeinApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'MOEIN ASSISTANT',
    theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3977E8)), scaffoldBackgroundColor: const Color(0xFFF4F6FA), appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF101B32), foregroundColor: Colors.white), cardTheme: CardThemeData(elevation: 0, color: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)))),
    home: const Directionality(textDirection: TextDirection.rtl, child: HomeScreen()),
  );
}

class HomeScreen extends StatefulWidget { const HomeScreen({super.key}); @override State<HomeScreen> createState() => _HomeScreenState(); }
class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  final Set<int> _visited = {0};

  void _selectPage(int value) {
    setState(() {
      _index = value;
      _visited.add(value);
    });
  }

  @override Widget build(BuildContext context) {
    final pages = [DashboardPage(onOpenTasks: () => _selectPage(3)), const ChatPage(), const VaultPage(), const WorkPage(), const SettingsPage()];
    return Scaffold(
      appBar: AppBar(title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('MOEIN', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2)), Text('دستیار هوشمند شخصی معین', style: TextStyle(fontSize: 11, color: Colors.white70))])),
      // Build a tab only when it is first visited. This keeps its state alive
      // while preventing database/plugin initialization in unopened tabs.
      body: IndexedStack(index: _index, children: List<Widget>.generate(pages.length, (i) => _visited.contains(i) ? pages[i] : const SizedBox.shrink())),
      bottomNavigationBar: NavigationBar(selectedIndex: _index, onDestinationSelected: _selectPage, destinations: const [
        NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'خانه'),
        NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat), label: 'گفت‌وگو'),
        NavigationDestination(icon: Icon(Icons.lock_outline), selectedIcon: Icon(Icons.lock), label: 'صندوقچه'),
        NavigationDestination(icon: Icon(Icons.folder_open), selectedIcon: Icon(Icons.folder), label: 'مدیریت'),
        NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'تنظیمات'),
      ]),
    );
  }
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.onOpenTasks});
  final VoidCallback onOpenTasks;
  @override Widget build(BuildContext context) {
    final now = Jalali.now();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF101B32), Color(0xFF244A83)]), borderRadius: BorderRadius.circular(22)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('سلام، خوش آمدی', style: TextStyle(color: Colors.white70)), const SizedBox(height: 6), const Text('من معین هستم؛ آماده‌ام کمکت کنم.', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold)), const SizedBox(height: 12),
        Text('${now.formatter.wN} ${now.formatter.d} ${now.formatter.mN} ${now.year}', style: const TextStyle(color: Colors.white70)),
        Text('ساعت ${intl.DateFormat('HH:mm').format(DateTime.now())}', style: const TextStyle(color: Colors.white70)),
      ])),
      const SizedBox(height: 14),
      const Card(child: ListTile(leading: Icon(Icons.offline_bolt, color: Color(0xFF3977E8)), title: Text('هسته محلی فعال است'), subtitle: Text('صندوقچه، کارها و اندیکاتور روی همین دستگاه ذخیره می‌شوند.'))),
      FutureBuilder<List<MoeinTask>>(
        future: LocalStore.instance.getTasks(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Card(child: ListTile(leading: Icon(Icons.info_outline), title: Text('خلاصه کارها فعلاً در دسترس نیست'), subtitle: Text('برای مشاهده و مدیریت کارها، بخش مدیریت را باز کن.')));
          if (!snapshot.hasData) return const Card(child: ListTile(leading: Icon(Icons.pending_actions), title: Text('در حال دریافت برنامه روزانه...')));
          final tasks = snapshot.data!;
          final open = tasks.where((task) => !task.done && task.replacedByTaskId == null).toList();
          final overdue = open.where((task) => task.dueAt != null && task.dueAt!.isBefore(DateTime.now())).length;
          return Card(child: ListTile(
            leading: const Icon(Icons.today, color: Color(0xFF3977E8)),
            title: Text('${open.length} کار باز · ${tasks.where((task) => task.done).length} کار انجام‌شده'),
            subtitle: Text(overdue == 0 ? 'کار عقب‌افتاده‌ای ثبت نشده است.' : '$overdue کار عقب‌افتاده داری؛ بهتر است اول آن‌ها را بررسی کنی.'),
            trailing: IconButton(onPressed: onOpenTasks, icon: const Icon(Icons.arrow_forward)),
            onTap: onOpenTasks,
          ));
        },
      ),
      const Card(child: ListTile(leading: Icon(Icons.mic, color: Color(0xFF3977E8)), title: Text('گفت‌وگوی صوتی'), subtitle: Text('در بخش گفت‌وگو، دکمه میکروفون را برای تبدیل گفتار به متن بزن.'))),
      const Card(child: ListTile(leading: Icon(Icons.cloud_outlined, color: Color(0xFF3977E8)), title: Text('اتصال هوش مصنوعی اختیاری'), subtitle: Text('برای پاسخ آنلاین باید کلید API شخصی را در تنظیمات وارد کنی. هزینه سرویس خارج از برنامه محاسبه می‌شود.'))),
      const Padding(padding: EdgeInsets.all(8), child: Text('نسخه توسعه‌ای ۰.۵.۱ · برخی قابلیت‌های سیستمی مانند بیدارباش دقیق، تماس و کنترل وای‌فای هنوز در این نسخه پیاده‌سازی نشده‌اند.', style: TextStyle(color: Colors.black54, fontSize: 12))),
    ]);
  }
}

class ChatPage extends StatefulWidget { const ChatPage({super.key}); @override State<ChatPage> createState() => _ChatPageState(); }
class _ChatPageState extends State<ChatPage> {
  final _input = TextEditingController(); final _speech = stt.SpeechToText();
  final List<Map<String, String>> _history = []; final List<_ChatLine> _lines = [];
  bool _busy = false, _listening = false, _speechReady = false;
  bool _ttsReady = false;
  String? _voiceError;
  @override void initState() { super.initState(); _initSpeech(); _initTts(); }
  Future<void> _initTts() async {
    try {
      await PersianTtsService.instance.initialize();
      if (mounted) setState(() { _ttsReady = true; _voiceError = null; });
    } catch (e) {
      if (mounted) setState(() { _ttsReady = false; _voiceError = e.toString(); });
    }
  }
  Future<void> _initSpeech() async {
    try {
      _speechReady = await _speech.initialize(
        onStatus: (s) {
          if (s == 'done' || s == 'notListening') {
            if (mounted) setState(() => _listening = false);
          }
        },
        onError: (e) {
          if (mounted) {
            setState(() => _listening = false);
            _notice('خطای تشخیص گفتار: ${e.errorMsg}');
          }
        },
      );
      if (mounted) setState(() {});
    } catch (e) {
      _speechReady = false;
      if (mounted) {
        setState(() => _listening = false);
        _notice('راه‌اندازی میکروفون ناموفق بود: $e');
      }
    }
  }
  @override void dispose() { _input.dispose(); _speech.stop(); super.dispose(); }
  Future<void> _listen() async {
    if (!_speechReady) { await _initSpeech(); }
    if (!_speechReady) { _notice('تشخیص گفتار در این دستگاه در دسترس نیست یا مجوز میکروفون داده نشده است.'); return; }
    if (_listening) { await _speech.stop(); setState(() => _listening = false); return; }
    setState(() => _listening = true);
    await _speech.listen(localeId: 'fa-IR', listenFor: const Duration(seconds: 45), pauseFor: const Duration(seconds: 4), onResult: (r) { _input.text = r.recognizedWords; _input.selection = TextSelection.collapsed(offset: _input.text.length); setState(() {}); });
  }
  void _notice(String s) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s))); }
  Future<void> _send() async {
    final text = _input.text.trim(); if (text.isEmpty || _busy) return;
    setState(() { _lines.add(_ChatLine(text, true)); _history.add({'role': 'user', 'content': text}); _input.clear(); _busy = true; });
    try {
      final answer = await AiService.instance.reply(_history);
      if (!mounted) return;
      setState(() { _lines.add(_ChatLine(answer, false)); _history.add({'role': 'assistant', 'content': answer}); });
      if (_ttsReady) {
        try {
          await PersianTtsService.instance.speak(answer);
        } catch (e) {
          if (mounted) _notice('پاسخ متنی آماده است، اما پخش صدای فارسی ناموفق بود: $e');
        }
      } else if (_voiceError != null && mounted) {
        _notice(_voiceError == null ? 'موتور صدای فارسی هنوز آماده نیست.' : 'موتور صدای فارسی آماده نشد: $_voiceError');
      }
    } catch (e) { if (mounted) { final msg = 'ارتباط با هوش مصنوعی برقرار نشد: $e'; setState(() => _lines.add(_ChatLine(msg, false))); } }
    finally { if (mounted) setState(() => _busy = false); }
  }
  Future<void> _askToSave() async {
    if (!mounted || _lines.isEmpty) return;
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('ذخیره گفت‌وگو در صندوقچه؟'), content: const Text('فقط با اجازه تو، متن این گفت‌وگو به‌صورت رمزگذاری‌شده روی گوشی ذخیره می‌شود.'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ذخیره نکن')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ذخیره کن'))]));
    if (ok == true) { final body = _lines.map((l) => '${l.mine ? 'شما' : 'معین'}: ${l.text}').join('\n\n'); final first = _lines.first.text; await LocalStore.instance.saveVaultEntry(title: first.length > 55 ? '${first.substring(0,55)}…' : first, body: body); _notice('گفت‌وگو در صندوقچه ذخیره شد.'); }
  }
  @override Widget build(BuildContext context) => Column(children: [
    if (_lines.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(12, 6, 12, 0), child: Row(children: [const Expanded(child: Text('گفت‌وگوی جاری', style: TextStyle(fontWeight: FontWeight.w600))), TextButton.icon(onPressed: _askToSave, icon: const Icon(Icons.save_outlined), label: const Text('ذخیره با اجازه من'))])),
    Expanded(child: _lines.isEmpty ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('سلام معین! پیام خود را بنویس یا میکروفون را بزن. برای پاسخ هوشمند آنلاین، کلید API را در تنظیمات وارد کن.'))) : ListView.builder(padding: const EdgeInsets.all(14), itemCount: _lines.length, itemBuilder: (c,i) { final l = _lines[i]; return Align(alignment: l.mine ? Alignment.centerRight : Alignment.centerLeft, child: Container(margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(12), constraints: const BoxConstraints(maxWidth: 340), decoration: BoxDecoration(color: l.mine ? Colors.white : const Color(0xFFE1EBFF), borderRadius: BorderRadius.circular(14)), child: SelectableText(l.text))); })),
    if (_busy) const LinearProgressIndicator(minHeight: 2),
    SafeArea(top: false, child: Padding(padding: const EdgeInsets.all(10), child: Row(children: [IconButton.filledTonal(onPressed: _listen, icon: Icon(_listening ? Icons.stop : Icons.mic), tooltip: 'گفتار فارسی'), const SizedBox(width: 6), Expanded(child: TextField(controller: _input, minLines: 1, maxLines: 4, textInputAction: TextInputAction.send, onSubmitted: (_) => _send(), decoration: const InputDecoration(hintText: 'پیامت را بنویس...', filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14)), borderSide: BorderSide.none)))), const SizedBox(width: 8), IconButton.filled(onPressed: _busy ? null : _send, icon: const Icon(Icons.send))]))),
  ]);
}
class _ChatLine { const _ChatLine(this.text, this.mine); final String text; final bool mine; }

class VaultPage extends StatefulWidget { const VaultPage({super.key}); @override State<VaultPage> createState() => _VaultPageState(); }
class _VaultPageState extends State<VaultPage> {
  final _search = TextEditingController(); List<VaultEntry> _entries = []; bool _loading = true;
  @override void initState() { super.initState(); _load(); }
  @override void dispose() { _search.dispose(); super.dispose(); }
  Future<void> _load() async { setState(() => _loading = true); final entries = await LocalStore.instance.searchVault(_search.text); if (mounted) setState(() { _entries = entries; _loading = false; }); }
  String _date(DateTime d) { final j = Jalali.fromDateTime(d); return '${j.year}/${j.month.toString().padLeft(2,'0')}/${j.day.toString().padLeft(2,'0')}'; }
  Future<void> _delete(VaultEntry e) async { final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('حذف یادداشت'), content: const Text('این مورد برای همیشه حذف شود؟'), actions: [TextButton(onPressed: () => Navigator.pop(c,false), child: const Text('انصراف')), FilledButton(onPressed: () => Navigator.pop(c,true), child: const Text('حذف'))])); if (ok == true) { await LocalStore.instance.deleteVaultEntry(e.id); await _load(); } }
  @override Widget build(BuildContext context) => Column(children: [Padding(padding: const EdgeInsets.all(12), child: TextField(controller: _search, onChanged: (_) => _load(), decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'جست‌وجو در صندوقچه...', suffixIcon: IconButton(onPressed: () { _search.clear(); _load(); }, icon: const Icon(Icons.close)), filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)))), Expanded(child: _loading ? const Center(child: CircularProgressIndicator()) : _entries.isEmpty ? const Center(child: Text('هنوز موردی ذخیره نشده است.')) : ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 12), itemCount: _entries.length, itemBuilder: (c,i) { final e = _entries[i]; return Card(child: ListTile(title: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis), subtitle: Text('${_date(e.createdAt)} · ${e.body.length} نویسه'), leading: const Icon(Icons.lock_outline, color: Color(0xFF3977E8)), trailing: PopupMenuButton<String>(onSelected: (v) { if (v == 'delete') _delete(e); }, itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text('حذف'))]), onTap: () => showDialog<void>(context: context, builder: (c) => AlertDialog(title: Text(e.title), content: SingleChildScrollView(child: SelectableText(e.body)), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('بستن'))])))); }))]);
}

class WorkPage extends StatefulWidget { const WorkPage({super.key}); @override State<WorkPage> createState() => _WorkPageState(); }
class _WorkPageState extends State<WorkPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  @override void dispose() { _tabs.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => Column(children: [TabBar(controller: _tabs, tabs: const [Tab(text: 'کارهای من'), Tab(text: 'اندیکاتور'), Tab(text: 'قوانین')]), Expanded(child: TabBarView(controller: _tabs, children: const [TasksTab(), LettersTab(), RulesTab()]))]);
}
class TasksTab extends StatefulWidget { const TasksTab({super.key}); @override State<TasksTab> createState() => _TasksTabState(); }
class _TasksTabState extends State<TasksTab> {
  List<MoeinTask> _tasks = [];
  String _filter = 'همه';
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final x = await LocalStore.instance.getTasks();
    if (mounted) setState(() { _tasks = x; _loading = false; });
  }

  List<MoeinTask> get _visibleTasks => _tasks.where((t) {
    if (_filter == 'باز') return !t.done && t.replacedByTaskId == null;
    if (_filter == 'انجام‌شده') return t.done;
    if (_filter == 'عقب‌افتاده') return !t.done && t.replacedByTaskId == null && t.dueAt != null && t.dueAt!.isBefore(DateTime.now());
    if (_filter == 'جایگزین‌شده') return t.replacedByTaskId != null;
    return true;
  }).toList();

  String _date(DateTime date) {
    final j = Jalali.fromDateTime(date);
    return '${j.year}/${j.month.toString().padLeft(2, '0')}/${j.day.toString().padLeft(2, '0')}';
  }

  Future<void> _editTask({MoeinTask? task, bool replacing = false}) async {
    final controller = TextEditingController(text: replacing ? '' : (task?.title ?? ''));
    DateTime? dueAt = task?.dueAt;
    int priority = task?.priority ?? 1;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, setDialogState) => AlertDialog(
        title: Text(replacing ? 'ثبت کار جایگزین' : task == null ? 'ثبت کار جدید' : 'ویرایش کار'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: controller, autofocus: true, maxLines: 2, decoration: const InputDecoration(labelText: 'عنوان کار', border: OutlineInputBorder())),
          const SizedBox(height: 14),
          DropdownButtonFormField<int>(
            value: priority,
            decoration: const InputDecoration(labelText: 'اولویت'),
            items: const [
              DropdownMenuItem(value: 2, child: Text('زیاد')),
              DropdownMenuItem(value: 1, child: Text('معمولی')),
              DropdownMenuItem(value: 0, child: Text('کم')),
            ],
            onChanged: (v) => setDialogState(() => priority = v ?? 1),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(dueAt == null ? 'بدون موعد' : 'موعد: ${_date(dueAt!)}'),
            trailing: const Icon(Icons.calendar_month),
            onTap: () async {
              final picked = await showDatePicker(
                context: dialogContext,
                initialDate: dueAt ?? DateTime.now(),
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
                helpText: 'انتخاب موعد انجام کار',
              );
              if (picked != null) setDialogState(() => dueAt = DateTime(picked.year, picked.month, picked.day, 23, 59));
            },
          ),
          if (dueAt != null) Align(alignment: Alignment.centerLeft, child: TextButton.icon(
            onPressed: () => setDialogState(() => dueAt = null),
            icon: const Icon(Icons.clear),
            label: const Text('حذف موعد'),
          )),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim().isNotEmpty), child: const Text('ذخیره')),
        ],
      )),
    );
    final title = controller.text.trim();
    controller.dispose();
    if (result != true || title.isEmpty) return;
    if (replacing && task != null) {
      await LocalStore.instance.replaceTask(task.id, title, dueAt: dueAt, priority: priority);
    } else if (task == null) {
      await LocalStore.instance.addTask(title, dueAt: dueAt, priority: priority);
    } else {
      await LocalStore.instance.updateTask(task.id, title: title, dueAt: dueAt, priority: priority);
    }
    await _load();
  }

  Future<void> _postponeTask(MoeinTask task) async {
    final picked = await showDatePicker(context: context, initialDate: task.dueAt != null && task.dueAt!.isAfter(DateTime.now()) ? task.dueAt! : DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime(2100), helpText: 'موکول‌کردن کار به تاریخ جدید');
    if (picked == null) return;
    await LocalStore.instance.rescheduleTask(task.id, DateTime(picked.year, picked.month, picked.day, 23, 59));
    await _load();
  }

  Future<void> _delete(MoeinTask task) async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: const Text('حذف کار'),
      content: Text('«${task.title}» حذف شود؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
      ],
    ));
    if (ok == true) { await LocalStore.instance.deleteTask(task.id); await _load(); }
  }

  @override
  Widget build(BuildContext context) {
    final tasks = _visibleTasks;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Row(children: [
          Expanded(child: Text('${_tasks.where((t) => !t.done && t.replacedByTaskId == null).length} کار باز · ${_tasks.where((t) => t.done).length} انجام‌شده', style: const TextStyle(fontWeight: FontWeight.w600))),
          FilledButton.icon(onPressed: () => _editTask(), icon: const Icon(Icons.add), label: const Text('کار جدید')),
        ]),
      ),
      SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          children: ['همه', 'باز', 'عقب‌افتاده', 'انجام‌شده', 'جایگزین‌شده'].map((f) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
            child: ChoiceChip(label: Text(f), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
          )).toList(),
        ),
      ),
      Expanded(child: _loading
        ? const Center(child: CircularProgressIndicator())
        : tasks.isEmpty
          ? const Center(child: Text('برای این فیلتر کاری وجود ندارد.'))
          : Builder(builder: (context) {
              final displayItems = <Object>[];
              String? lastDay;
              for (final task in tasks) {
                final dayKey = task.dueAt == null ? 'بدون موعد' : _date(task.dueAt!);
                if (dayKey != lastDay) { displayItems.add(_TaskDayHeader(dayKey)); lastDay = dayKey; }
                displayItems.add(task);
              }
              return ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              itemCount: displayItems.length,
              itemBuilder: (context, index) {
                final item = displayItems[index];
                if (item is _TaskDayHeader) {
                  if (item.label == 'بدون موعد') return Padding(padding: const EdgeInsets.fromLTRB(8, 12, 8, 4), child: Text(item.label, style: const TextStyle(fontWeight: FontWeight.bold)));
                  final dayTask = tasks.firstWhere((t) => t.dueAt != null && _date(t.dueAt!) == item.label);
                  return Padding(padding: const EdgeInsets.fromLTRB(8, 12, 8, 4), child: Text('${_weekday(dayTask.dueAt!)} · ${item.label}', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF244A83))));
                }
                final task = item as MoeinTask;
                final replaced = task.replacedByTaskId != null;
                final overdue = !task.done && !replaced && task.dueAt != null && task.dueAt!.isBefore(DateTime.now());
                final priorityLabel = task.priority == 2 ? 'زیاد' : task.priority == 0 ? 'کم' : 'معمولی';
                final priorityColor = task.priority == 2 ? Colors.red : task.priority == 0 ? Colors.blueGrey : Colors.orange;
                return Card(child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Checkbox(value: task.done, onChanged: replaced ? null : (v) async { await LocalStore.instance.setTaskDone(task.id, v ?? false); await _load(); }),
                    Expanded(child: InkWell(
                      onTap: replaced ? null : () => _editTask(task: task),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(task.title, style: TextStyle(fontWeight: FontWeight.w600, decoration: task.done || replaced ? TextDecoration.lineThrough : null, color: task.done || replaced ? Colors.black54 : null)),
                        const SizedBox(height: 4),
                        Wrap(spacing: 8, children: [
                          Text('اولویت: $priorityLabel', style: TextStyle(fontSize: 11, color: priorityColor)),
                          if (replaced) const Text('جایگزین‌شده · سابقه حفظ شده', style: TextStyle(fontSize: 11, color: Colors.blueGrey)),
                          if (task.replacesTaskId != null) const Text('این کار جایگزین کار قبلی است', style: TextStyle(fontSize: 11, color: Colors.teal)),
                          if (task.dueAt != null) Text('موعد: ${_date(task.dueAt!)}', style: TextStyle(fontSize: 11, color: overdue ? Colors.red : Colors.black54)),
                          if (overdue) const Text('عقب‌افتاده', style: TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.bold)),
                        ]),
                      ]),
                    )),
                    if (!replaced) PopupMenuButton<String>(onSelected: (value) { if (value == 'edit') _editTask(task: task); if (value == 'postpone') _postponeTask(task); if (value == 'replace') _editTask(task: task, replacing: true); if (value == 'delete') _delete(task); }, itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('ویرایش کار')), PopupMenuItem(value: 'postpone', child: Text('موکول به روز دیگر')), PopupMenuItem(value: 'replace', child: Text('جایگزینی با حفظ سابقه')), if (task.replacesTaskId == null) PopupMenuItem(value: 'delete', child: Text('حذف کار'))], icon: const Icon(Icons.more_vert)),
                  ]),
                ));
              },
            );
          })),
    ]);
  }

  String _weekday(DateTime date) {
    const names = ['شنبه', 'یکشنبه', 'دوشنبه', 'سه‌شنبه', 'چهارشنبه', 'پنجشنبه', 'جمعه'];
    return names[(date.weekday + 1) % 7];
  }
}

class _TaskDayHeader { const _TaskDayHeader(this.label); final String label; }

class LettersTab extends StatefulWidget { const LettersTab({super.key}); @override State<LettersTab> createState() => _LettersTabState(); }
class _LettersTabState extends State<LettersTab> {
  List<MoeinLetter> _letters = [];
  final _search = TextEditingController();
  bool _saving = false;

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _search.dispose(); super.dispose(); }

  Future<void> _load() async {
    final x = await LocalStore.instance.searchLetters(_search.text);
    if (mounted) setState(() => _letters = x);
  }

  String _jalaliDate(DateTime date) {
    final j = Jalali.fromDateTime(date);
    return '${j.year}/${j.month.toString().padLeft(2, '0')}/${j.day.toString().padLeft(2, '0')}';
  }

  Future<void> _add() async {
    final title = TextEditingController();
    String category = 'نامه اداری';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, setD) => AlertDialog(
        title: const Text('ثبت نامه در اندیکاتور'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.auto_awesome),
            title: Text('شماره و تاریخ به‌صورت خودکار ثبت می‌شود'),
            subtitle: Text('شماره یکتا بر اساس تاریخ شمسی و ترتیب ثبت همان روز ساخته خواهد شد.'),
          ),
          TextField(controller: title, autofocus: true, decoration: const InputDecoration(labelText: 'موضوع نامه')),
          DropdownButtonFormField<String>(
            value: category,
            items: const ['نامه اداری', 'لایحه مالیاتی', 'نامه داخلی', 'نامه وارده', 'نامه صادره', 'سایر']
                .map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(),
            onChanged: (v) => setD(() => category = v ?? category),
            decoration: const InputDecoration(labelText: 'دسته‌بندی'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(c, title.text.trim().isNotEmpty), child: const Text('ثبت')),
        ],
      )),
    );

    if (ok == true && title.text.trim().isNotEmpty) {
      setState(() => _saving = true);
      try {
        await LocalStore.instance.addLetter(title: title.text.trim(), category: category);
        await _load();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('نامه با شماره اندیکاتور خودکار ثبت شد.')));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ثبت نامه ناموفق بود: $e')));
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }
    title.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        Expanded(child: TextField(
          controller: _search,
          onChanged: (_) => _load(),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'جست‌وجوی شماره یا موضوع...', border: OutlineInputBorder()),
        )),
        const SizedBox(width: 8),
        IconButton.filled(onPressed: _saving ? null : _add, icon: const Icon(Icons.add)),
      ]),
    ),
    Expanded(child: _letters.isEmpty
      ? const Center(child: Text('نامه‌ای ثبت نشده است.'))
      : ListView.builder(
          itemCount: _letters.length,
          itemBuilder: (context, index) {
            final letter = _letters[index];
            return Card(child: ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text('${letter.number} · ${letter.title}'),
              subtitle: Text('${letter.category} · تاریخ ثبت: ${_jalaliDate(letter.createdAt.toLocal())}'),
            ));
          },
        )),
  ]);
}

class RulesTab extends StatefulWidget {
  const RulesTab({super.key});
  @override
  State<RulesTab> createState() => _RulesTabState();
}

class _RulesTabState extends State<RulesTab> {
  late final Future<Map<String, dynamic>> _data = _load();

  Future<Map<String, dynamic>> _load() async {
    final rules = await rootBundle.loadString('assets/knowledge/assistant_rules_fa.md');
    final sourceText = await rootBundle.loadString('assets/knowledge/legal_sources_fa.json');
    final sourceData = jsonDecode(sourceText) as Map<String, dynamic>;
    return {'rules': rules, 'sources': sourceData};
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.hasError) return Center(child: Padding(
        padding: const EdgeInsets.all(20),
        child: Text('بارگذاری قوانین با خطا روبه‌رو شد: ${snapshot.error}'),
      ));
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      final rules = snapshot.data!['rules'] as String;
      final sourceData = snapshot.data!['sources'] as Map<String, dynamic>;
      final sources = (sourceData['sources'] as List<dynamic>? ?? const []);
      return ListView(padding: const EdgeInsets.all(12), children: [
        const Card(child: ListTile(
          leading: Icon(Icons.gavel, color: Color(0xFF3977E8)),
          title: Text('قوانین و دستورالعمل‌های معین'),
          subtitle: Text('منشور رفتاری دستیار و فهرست منابع رسمی حقوقی و مقرراتی'),
        )),
        Card(child: ExpansionTile(
          initiallyExpanded: true,
          leading: const Icon(Icons.rule),
          title: const Text('منشور رفتاری و تخصصی معین'),
          subtitle: const Text('قواعد پاسخ‌گویی، مالی، حقوقی، برنامه‌ریزی و حریم خصوصی'),
          children: [Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText(rules, textDirection: TextDirection.rtl),
          )],
        )),
        Card(child: ExpansionTile(
          leading: const Icon(Icons.account_balance),
          title: const Text('فهرست منابع رسمی قوانین'),
          subtitle: Text('${sources.length} منبع اولیه · نیازمند بررسی اعتبار هنگام استفاده'),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(sourceData['notice_fa']?.toString() ?? ''),
            ),
            ...sources.map((item) {
              final source = item as Map<String, dynamic>;
              final coverage = (source['coverage'] as List<dynamic>? ?? const []).join('، ');
              return ListTile(
                title: Text(source['name_fa']?.toString() ?? ''),
                subtitle: Text('${source['domain'] ?? ''} · $coverage'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('نشانی منبع: ${source['url'] ?? ''}')),
                ),
              );
            }),
          ],
        )),
        const Padding(
          padding: EdgeInsets.all(8),
          child: Text('توجه: این بخش شامل منشور رفتاری و فهرست منابع است؛ متن کامل قوانین و آرشیو به‌روز مقررات هنوز به برنامه افزوده نشده است. هنگام استناد، نسخه معتبر و جاری باید از منبع رسمی بررسی شود.', style: TextStyle(color: Colors.black54)),
        ),
      ]);
    },
  );
}

class SettingsPage extends StatefulWidget { const SettingsPage({super.key}); @override State<SettingsPage> createState() => _SettingsPageState(); }
class _SettingsPageState extends State<SettingsPage> {
  final _key = TextEditingController();
  bool _configured = false, _loading = true, _testingVoice = false, _testingApi = false;
  Future<void> _testVoice() async {
    if (_testingVoice) return;
    setState(() => _testingVoice = true);
    try {
      await PersianTtsService.instance.speak('همانطور که کوه ها در برابر باد و باران پایدارند، اما به مرور زمان خرد و پخش می شوند، انسان نیز باید در برابر مشکلات قوی باشد، اما با خرد و خویشتن داری در زندگی به پیش برود.');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('صدای فارسی معین با موتور مستقل و آفلاین پخش شد.'),
        ));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 7),
        content: Text(e.toString().replaceFirst('Exception: ', '')),
      ));
    } finally {
      if (mounted) setState(() => _testingVoice = false);
    }
  }
  @override void initState() { super.initState(); _load(); }
  @override void dispose() { _key.dispose(); super.dispose(); }
  Future<void> _load() async {
    final x = await AiService.instance.isConfigured();
    if (mounted) setState(() { _configured = x; _loading = false; });
  }

  Future<void> _save() async {
    if (_key.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ابتدا کلید API را وارد کن.')));
      return;
    }
    try {
      await AiService.instance.saveApiKey(_key.text);
      _key.clear();
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ذخیره کلید در فضای امن تأیید شد. اکنون اتصال را آزمایش کن.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  Future<void> _testApi() async {
    if (_testingApi) return;
    setState(() => _testingApi = true);
    try {
      await AiService.instance.testConnection();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتصال API موفق است؛ پاسخ‌گویی آنلاین آماده استفاده است.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(duration: const Duration(seconds: 7), content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _testingApi = false);
    }
  }
  Future<void> _remove() async { await AiService.instance.clearApiKey(); await _load(); }
  @override Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('اتصال اختیاری به ChatGPT', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)), const SizedBox(height: 8),
    const Text('برای استفاده از پاسخ آنلاین، کلید API شخصی خودت را وارد کن. این سرویس رایگان نامحدود نیست و هزینه مصرف را ارائه‌دهنده API دریافت می‌کند. کلید فقط در فضای امن گوشی نگهداری می‌شود؛ با این حال استفاده مستقیم از کلید در اپلیکیشن موبایل ریسک افشای آن دارد. برای امنیت سازمانی، واسط سرور امن توصیه می‌شود.'), const SizedBox(height: 12),
    TextField(controller: _key, obscureText: true, decoration: const InputDecoration(labelText: 'کلید API', border: OutlineInputBorder())), const SizedBox(height: 8), FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('ذخیره کلید')),
    if (!_loading) ...[
      ListTile(
        leading: Icon(_configured ? Icons.cloud_done : Icons.cloud_off),
        title: Text(_configured ? 'کلید API در گوشی ذخیره شده است' : 'کلید API در گوشی پیدا نشد'),
        subtitle: Text(_configured ? 'برای اطمینان از اعتبار کلید، اتصال را آزمایش کن.' : 'اگر قبلاً کلید را وارد کرده بودی، ممکن است پس از نصب مجدد یا تغییر امضای برنامه پاک شده باشد؛ دوباره ذخیره‌اش کن.'),
        trailing: _configured ? TextButton(onPressed: _remove, child: const Text('حذف کلید')) : null,
      ),
      if (_configured) FilledButton.tonalIcon(
        onPressed: _testingApi ? null : _testApi,
        icon: _testingApi ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.wifi_tethering),
        label: Text(_testingApi ? 'در حال آزمایش اتصال...' : 'آزمایش اتصال API'),
      ),
    ],
    const Divider(height: 28),
    const Text('آزمایش صدای فارسی', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
    const SizedBox(height: 8),
    const Text('برای شنیدن پاسخ‌ها، موتور تبدیل متن به گفتار و موتور مستقل فارسی همراه برنامه نصب می‌شود و برای تولید صدا به اینترنت یا صدای Samsung و Google وابسته نیست.'),
    const SizedBox(height: 8),
    FilledButton.tonalIcon(
      onPressed: _testingVoice ? null : _testVoice,
      icon: _testingVoice ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.volume_up),
      label: Text(_testingVoice ? 'در حال آزمایش...' : 'پخش صدای آزمایشی معین'),
    ),
    const Divider(height: 28), const Text('حریم خصوصی', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)), const ListTile(leading: Icon(Icons.lock), title: Text('صندوقچه با AES-256-GCM رمزگذاری می‌شود'), subtitle: Text('کلید رمزگذاری در فضای امن سیستم‌عامل ذخیره می‌شود. حذف برنامه یا پاک‌شدن داده‌های امن ممکن است بازیابی صندوقچه را ناممکن کند؛ نسخه پشتیبان رمزگذاری‌شده هنوز باید تکمیل شود.')),
    const Divider(height: 28), const Text('وضعیت قابلیت‌ها', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)), const ListTile(leading: Icon(Icons.check_circle, color: Colors.green), title: Text('چت متنی، گفتار به متن، خواندن پاسخ، صندوقچه، کارها و اندیکاتور محلی')), const ListTile(leading: Icon(Icons.pending_outlined), title: Text('آلارم دقیق پس‌زمینه، بکاپ و بازیابی، جست‌وجوی داخل فایل‌ها و کنترل تماس/سیستم‌عامل در نسخه‌های بعدی')),
  ]);
}
