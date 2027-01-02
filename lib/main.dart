import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const accent = Color(0xFF6C5CE7);
const accent2 = Color(0xFF00C2D1);
const surface = Color(0xFF1B1D2A);

void main() => runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: accent,
        scaffoldBackgroundColor: const Color(0xFF10111A),
      ),
      home: const Directionality(
          textDirection: TextDirection.rtl, child: Home()),
    ));

String label(int q) => q == -1 ? 'اسأل أولاً' : q == 0 ? 'أعلى جودة' : '${q}p';

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  static const channel = MethodChannel('downloader');
  final input = TextEditingController();
  final pending = <String>[];
  List<Map> items = [];
  Timer? timer;
  int quality = -1;
  bool busy = false;
  bool logged = false;
  String lastClip = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    timer = Timer.periodic(const Duration(seconds: 1), (_) => refresh());
    checkClipboard();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    input.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) checkClipboard();
  }

  List<String> linksIn(String text) => RegExp(r'https?://\S+')
      .allMatches(text)
      .map((m) => m.group(0)!)
      .toList();

  Future<void> checkClipboard() async {
    await Future.delayed(const Duration(milliseconds: 700));
    final text = (await Clipboard.getData('text/plain'))?.text ?? '';
    if (!mounted || text == lastClip) return;
    lastClip = text;
    final site = RegExp(r'^https?://([\w-]+\.)*(x|twitter|tiktok)\.com/');
    process(linksIn(text).where(site.hasMatch).toList());
  }

  Future<void> process(List<String> links) async {
    pending.addAll(links);
    if (busy) return;
    busy = true;
    while (pending.isNotEmpty && mounted) {
      final url = pending.first;
      setState(() {});
      if (quality == -1) {
        await ask(url);
      } else {
        await add(url, quality);
      }
      pending.removeAt(0);
    }
    busy = false;
    if (mounted) setState(() {});
  }

  Future<void> add(String url, int q) =>
      channel.invokeMethod('add', {'links': [url], 'quality': q});

  void message(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  Future<void> ask(String url) async {
    try {
      final info = await channel.invokeMapMethod('info', {'url': url});
      if (!mounted || info == null) return;
      var options = (info['options'] as List).cast<Map>();
      if (options.isEmpty) {
        options = [
          {'q': 0, 'size': 0}
        ];
      }
      final thumb = info['thumbnail'] as String?;
      final selected = <int>{options.first['q'] as int};
      final result = await showModalBottomSheet<Set<int>>(
        context: context,
        isScrollControlled: true,
        backgroundColor: surface,
        showDragHandle: true,
        builder: (context) => Directionality(
          textDirection: TextDirection.rtl,
          child: StatefulBuilder(
            builder: (context, update) => SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(children: [
                  if (thumb != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.network(thumb,
                          height: 190,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.movie, size: 80)),
                    ),
                  const SizedBox(height: 12),
                  for (final o in options)
                    Card(
                      color: selected.contains(o['q'])
                          ? accent.withValues(alpha: 0.35)
                          : Colors.white10,
                      child: CheckboxListTile(
                        value: selected.contains(o['q']),
                        secondary: const Icon(Icons.hd_outlined),
                        title: Text(label(o['q'] as int)),
                        subtitle: Text((o['size'] as int) == 0
                            ? 'الحجم غير معروف'
                            : 'تقريباً ${((o['size'] as int) / 1048576).toStringAsFixed(1)} MB'),
                        onChanged: (v) => update(() => v == true
                            ? selected.add(o['q'] as int)
                            : selected.remove(o['q'])),
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52)),
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('تنزيل'),
                    onPressed: selected.isEmpty
                        ? null
                        : () => Navigator.pop(context, selected),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
      for (final q in result ?? <int>{}) {
        await add(url, q);
      }
    } on PlatformException catch (e) {
      if (mounted) message('فشل الفحص: ${e.message}');
    }
  }

  Future<void> refresh() async {
    final list = await channel.invokeListMethod<Map>('list');
    final state = await channel.invokeMethod<bool>('logged');
    if (mounted) {
      setState(() {
        items = list ?? [];
        logged = state ?? false;
      });
    }
  }

  Future<void> login() async {
    if (!logged) {
      await channel.invokeMethod('login');
      return;
    }
    final out = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل خروج من X؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('خروج')),
        ],
      ),
    );
    if (out == true) await channel.invokeMethod('logout');
  }

  Future<void> paste() async {
    final data = await Clipboard.getData('text/plain');
    if (data?.text != null) input.text = '${input.text}${data!.text}\n';
  }

  void start() {
    final links = linksIn(input.text);
    if (links.isEmpty) return message('الصق رابط الأول');
    input.clear();
    FocusScope.of(context).unfocus();
    process(links);
  }

  Widget header() => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [accent, accent2]),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(children: [
          const Icon(Icons.cloud_download_rounded, size: 40),
          const SizedBox(width: 12),
          const Expanded(
            child: Text('منزل المقاطع',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          ),
          FilledButton.tonalIcon(
            onPressed: login,
            icon: Icon(logged ? Icons.check_circle : Icons.login),
            label: Text(logged ? 'X متصل' : 'دخول X'),
          ),
        ]),
      );

  Widget itemCard(Map it) {
    final status = it['status'] as String;
    final progress = it['progress'] as int;
    final url = it['url'] as String;
    final (icon, color, text) = switch (status) {
      'running' => (Icons.downloading, accent2, 'بينزل $progress%'),
      'waiting' => (Icons.schedule, Colors.amber, 'مستني دوره'),
      'done' => (Icons.check_circle, Colors.greenAccent, 'خلص'),
      _ => (Icons.error, Colors.redAccent, 'فشل: ${it['error']}'),
    };
    return Card(
      color: surface,
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(children: [
        ListTile(
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.18),
            child: Icon(icon, color: color),
          ),
          title: Text(url.contains('tiktok') ? 'مقطع تيك توك' : 'مقطع X'),
          subtitle: Text('${label(it['quality'] as int)} • $text',
              maxLines: 4, overflow: TextOverflow.ellipsis),
          trailing: status == 'failed'
              ? IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () =>
                      channel.invokeMethod('retry', {'id': it['id']}),
                )
              : null,
        ),
        if (status == 'running')
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: LinearProgressIndicator(
              value: progress / 100,
              minHeight: 8,
              color: accent2,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          header(),
          const SizedBox(height: 16),
          TextField(
            controller: input,
            minLines: 2,
            maxLines: 5,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              hintText: 'https://...',
              filled: true,
              fillColor: surface,
              suffixIcon: IconButton(
                  onPressed: paste, icon: const Icon(Icons.content_paste)),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final q in [-1, 0, 1080, 720, 480])
              ChoiceChip(
                label: Text(label(q)),
                selected: quality == q,
                onSelected: (_) => setState(() => quality = q),
              ),
          ]),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: start,
            style: FilledButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(54)),
            icon: const Icon(Icons.download_rounded),
            label: const Text('تنزيل', style: TextStyle(fontSize: 18)),
          ),
          if (pending.isNotEmpty) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
            Text('جاري فحص الرابط... (${pending.length})'),
          ],
          const SizedBox(height: 20),
          if (items.isEmpty)
            const Column(children: [
              Icon(Icons.video_library_outlined,
                  size: 70, color: Colors.white24),
              Text('انسخ رابط وافتح التطبيق',
                  style: TextStyle(color: Colors.white54)),
            ])
          else
            for (final it in items.reversed) itemCard(it),
        ]),
      ),
    );
  }
}