import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:intl/intl.dart' as intl;
import 'package:shamsi_date/shamsi_date.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'services/ai_service.dart';
import 'services/local_store.dart';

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
  @override Widget build(BuildContext context) {
    final pages = [const DashboardPage(), const ChatPage(), const VaultPage(), const WorkPage(), const SettingsPage()];
    return Scaffold(
      appBar: AppBar(title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('MOEIN', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2)), Text('دستیار هوشمند شخصی معین', style: TextStyle(fontSize: 11, color: Colors.white70))])),
      body: pages[_index],
      bottomNavigationBar: NavigationBar(selectedIndex: _index, onDestinationSelected: (v) => setState(() => _index = v), destinations: const [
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
  const DashboardPage({super.key});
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
      const Card(child: ListTile(leading: Icon(Icons.mic, color: Color(0xFF3977E8)), title: Text('گفت‌وگوی صوتی'), subtitle: Text('در بخش گفت‌وگو، دکمه میکروفون را برای تبدیل گفتار به متن بزن.'))),
      const Card(child: ListTile(leading: Icon(Icons.cloud_outlined, color: Color(0xFF3977E8)), title: Text('اتصال هوش مصنوعی اختیاری'), subtitle: Text('برای پاسخ آنلاین باید کلید API شخصی را در تنظیمات وارد کنی. هزینه سرویس خارج از برنامه محاسبه می‌شود.'))),
      const Padding(padding: EdgeInsets.all(8), child: Text('نسخه توسعه‌ای ۰.۳ · برخی قابلیت‌های سیستمی مانند بیدارباش دقیق، تماس و کنترل وای‌فای هنوز در این نسخه پیاده‌سازی نشده‌اند.', style: TextStyle(color: Colors.black54, fontSize: 12))),
    ]);
  }
}

class ChatPage extends StatefulWidget { const ChatPage({super.key}); @override State<ChatPage> createState() => _ChatPageState(); }
class _ChatPageState extends State<ChatPage> {
  final _input = TextEditingController(); final _speech = stt.SpeechToText(); final _tts = FlutterTts();
  final List<Map<String, String>> _history = []; final List<_ChatLine> _lines = [];
  bool _busy = false, _listening = false, _askedToSave = false, _speechReady = false;
  @override void initState() { super.initState(); _initSpeech(); _tts.setLanguage('fa-IR'); _tts.setSpeechRate(0.48); }
  Future<void> _initSpeech() async { _speechReady = await _speech.initialize(onStatus: (s) { if (s == 'done' || s == 'notListening') { if (mounted) setState(() => _listening = false); } }, onError: (_) { if (mounted) setState(() => _listening = false); }); if (mounted) setState(() {}); }
  @override void dispose() { _input.dispose(); _speech.stop(); _tts.stop(); super.dispose(); }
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
      await _tts.speak(answer);
    } catch (e) { if (mounted) { final msg = 'ارتباط با هوش مصنوعی برقرار نشد: $e'; setState(() => _lines.add(_ChatLine(msg, false))); } }
    finally { if (mounted) { setState(() => _busy = false); if (!_askedToSave) { _askedToSave = true; WidgetsBinding.instance.addPostFrameCallback((_) => _askToSave()); } } }
  }
  Future<void> _askToSave() async {
    if (!mounted || _lines.isEmpty) return;
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('ذخیره گفت‌وگو در صندوقچه؟'), content: const Text('فقط با اجازه تو، متن این گفت‌وگو به‌صورت رمزگذاری‌شده روی گوشی ذخیره می‌شود.'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ذخیره نکن')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ذخیره کن'))]));
    if (ok == true) { final body = _lines.map((l) => '${l.mine ? 'شما' : 'معین'}: ${l.text}').join('\n\n'); final first = _lines.first.text; await LocalStore.instance.saveVaultEntry(title: first.length > 55 ? '${first.substring(0,55)}…' : first, body: body); _notice('گفت‌وگو در صندوقچه ذخیره شد.'); }
  }
  @override Widget build(BuildContext context) => Column(children: [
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
  late final TabController _tabs = TabController(length: 2, vsync: this);
  @override void dispose() { _tabs.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => Column(children: [TabBar(controller: _tabs, tabs: const [Tab(text: 'کارهای من'), Tab(text: 'اندیکاتور')]), Expanded(child: TabBarView(controller: _tabs, children: const [TasksTab(), LettersTab()]))]);
}
class TasksTab extends StatefulWidget { const TasksTab({super.key}); @override State<TasksTab> createState() => _TasksTabState(); }
class _TasksTabState extends State<TasksTab> {
  List<MoeinTask> _tasks = []; final _controller = TextEditingController();
  @override void initState() { super.initState(); _load(); }
  @override void dispose() { _controller.dispose(); super.dispose(); }
  Future<void> _load() async { final x = await LocalStore.instance.getTasks(); if (mounted) setState(() => _tasks = x); }
  Future<void> _add() async { final t = _controller.text.trim(); if (t.isEmpty) return; await LocalStore.instance.addTask(t); _controller.clear(); await _load(); }
  @override Widget build(BuildContext context) => Column(children: [Padding(padding: const EdgeInsets.all(12), child: Row(children: [Expanded(child: TextField(controller: _controller, onSubmitted: (_) => _add(), decoration: const InputDecoration(hintText: 'کار جدید...', border: OutlineInputBorder()))), IconButton.filled(onPressed: _add, icon: const Icon(Icons.add))])), Expanded(child: _tasks.isEmpty ? const Center(child: Text('هنوز کاری ثبت نشده است.')) : ListView(children: _tasks.map((t) => Card(child: CheckboxListTile(value: t.done, onChanged: (v) async { await LocalStore.instance.setTaskDone(t.id, v ?? false); await _load(); }, title: Text(t.title, style: TextStyle(decoration: t.done ? TextDecoration.lineThrough : null)), secondary: IconButton(onPressed: () async { await LocalStore.instance.deleteTask(t.id); await _load(); }, icon: const Icon(Icons.delete_outline))))).toList()))]);
}
class LettersTab extends StatefulWidget { const LettersTab({super.key}); @override State<LettersTab> createState() => _LettersTabState(); }
class _LettersTabState extends State<LettersTab> {
  List<MoeinLetter> _letters = []; final _search = TextEditingController();
  @override void initState() { super.initState(); _load(); }
  @override void dispose() { _search.dispose(); super.dispose(); }
  Future<void> _load() async { final x = await LocalStore.instance.searchLetters(_search.text); if (mounted) setState(() => _letters = x); }
  Future<void> _add() async {
    final no = TextEditingController(), title = TextEditingController(); String cat = 'نامه اداری';
    final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c,setD) => AlertDialog(title: const Text('ثبت نامه در اندیکاتور'), content: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: no, decoration: const InputDecoration(labelText: 'شماره اندیکاتور')), TextField(controller: title, decoration: const InputDecoration(labelText: 'موضوع نامه')), DropdownButtonFormField<String>(value: cat, items: const ['نامه اداری','لایحه مالیاتی','نامه داخلی','نامه وارده','نامه صادره','سایر'].map((x) => DropdownMenuItem(value:x, child:Text(x))).toList(), onChanged: (v) => setD(() => cat = v ?? cat), decoration: const InputDecoration(labelText: 'دسته‌بندی'))]), actions: [TextButton(onPressed: () => Navigator.pop(c,false), child: const Text('انصراف')), FilledButton(onPressed: () => Navigator.pop(c, no.text.trim().isNotEmpty && title.text.trim().isNotEmpty), child: const Text('ثبت'))])));
    if (ok == true) { try { await LocalStore.instance.addLetter(number: no.text.trim(), title: title.text.trim(), category: cat); } catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('شماره اندیکاتور تکراری است.'))); } await _load(); }
    no.dispose(); title.dispose();
  }
  @override Widget build(BuildContext context) => Column(children: [Padding(padding: const EdgeInsets.all(12), child: Row(children: [Expanded(child: TextField(controller: _search, onChanged: (_) => _load(), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'جست‌وجوی شماره یا موضوع...', border: OutlineInputBorder()))), IconButton.filled(onPressed: _add, icon: const Icon(Icons.add))])), Expanded(child: _letters.isEmpty ? const Center(child: Text('نامه‌ای ثبت نشده است.')) : ListView(children: _letters.map((l) => Card(child: ListTile(leading: const Icon(Icons.description_outlined), title: Text('${l.number} · ${l.title}'), subtitle: Text(l.category)))).toList()))]);
}

class SettingsPage extends StatefulWidget { const SettingsPage({super.key}); @override State<SettingsPage> createState() => _SettingsPageState(); }
class _SettingsPageState extends State<SettingsPage> {
  final _key = TextEditingController(); bool _configured = false, _loading = true;
  @override void initState() { super.initState(); _load(); }
  @override void dispose() { _key.dispose(); super.dispose(); }
  Future<void> _load() async { final x = await AiService.instance.isConfigured(); if (mounted) setState(() { _configured = x; _loading = false; }); }
  Future<void> _save() async { if (_key.text.trim().isEmpty) return; await AiService.instance.saveApiKey(_key.text); _key.clear(); await _load(); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('کلید در فضای امن دستگاه ذخیره شد.'))); }
  Future<void> _remove() async { await AiService.instance.clearApiKey(); await _load(); }
  @override Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('اتصال اختیاری به ChatGPT', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)), const SizedBox(height: 8),
    const Text('برای استفاده از پاسخ آنلاین، کلید API شخصی خودت را وارد کن. این سرویس رایگان نامحدود نیست و هزینه مصرف را ارائه‌دهنده API دریافت می‌کند. کلید فقط در فضای امن گوشی نگهداری می‌شود؛ با این حال استفاده مستقیم از کلید در اپلیکیشن موبایل ریسک افشای آن دارد. برای امنیت سازمانی، واسط سرور امن توصیه می‌شود.'), const SizedBox(height: 12),
    TextField(controller: _key, obscureText: true, decoration: const InputDecoration(labelText: 'کلید API', border: OutlineInputBorder())), const SizedBox(height: 8), FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('ذخیره کلید')),
    if (!_loading) ListTile(leading: Icon(_configured ? Icons.cloud_done : Icons.cloud_off), title: Text(_configured ? 'کلید API تنظیم شده است' : 'اتصال API تنظیم نشده'), trailing: _configured ? TextButton(onPressed: _remove, child: const Text('حذف کلید')) : null),
    const Divider(height: 28), const Text('حریم خصوصی', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)), const ListTile(leading: Icon(Icons.lock), title: Text('صندوقچه با AES-256-GCM رمزگذاری می‌شود'), subtitle: Text('کلید رمزگذاری در فضای امن سیستم‌عامل ذخیره می‌شود. حذف برنامه یا پاک‌شدن داده‌های امن ممکن است بازیابی صندوقچه را ناممکن کند؛ نسخه پشتیبان رمزگذاری‌شده هنوز باید تکمیل شود.')),
    const Divider(height: 28), const Text('وضعیت قابلیت‌ها', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)), const ListTile(leading: Icon(Icons.check_circle, color: Colors.green), title: Text('چت متنی، گفتار به متن، خواندن پاسخ، صندوقچه، کارها و اندیکاتور محلی')), const ListTile(leading: Icon(Icons.pending_outlined), title: Text('آلارم دقیق پس‌زمینه، بکاپ و بازیابی، جست‌وجوی داخل فایل‌ها، بانک قوانین و کنترل تماس/سیستم‌عامل در نسخه‌های بعدی')),
  ]);
}
