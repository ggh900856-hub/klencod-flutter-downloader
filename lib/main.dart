import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Directionality(textDirection: TextDirection.rtl, child: Home()),
    ));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  static const channel = MethodChannel('downloader');
  static const qualities = {
    0: 'أعلى جودة',
    1080: '1080p',
    720: '720p',
    480: '480p',
  };
  final input = TextEditingController();
  List<Map> items = [];
  Timer? timer;
  int quality = 0;

  @override
  void initState() {
    super.initState();
    refresh();
    timer = Timer.periodic(const Duration(seconds: 1), (_) => refresh());
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    final list = await channel.invokeListMethod<Map>('list');
    if (mounted) setState(() => items = list ?? []);
  }

  Future<void> paste() async {
    final data = await Clipboard.getData('text/plain');
    if (data?.text != null) input.text = '${input.text}${data!.text}\n';
  }

  Future<void> start() async {
    final links = RegExp(r'https?://\S+')
        .allMatches(input.text)
        .map((m) => m.group(0)!)
        .toList();
    if (links.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('الصق رابط الأول')));
      return;
    }
    await channel.invokeMethod('add', {'links': links, 'quality': quality});
    input.clear();
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('منزل المقاطع')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          TextField(
            controller: input,
            minLines: 3,
            maxLines: 6,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              hintText: 'الصق الروابط، كل رابط في سطر',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final q in qualities.entries)
                ChoiceChip(
                  label: Text(q.value),
                  selected: quality == q.key,
                  onSelected: (_) => setState(() => quality = q.key),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(children: [
            OutlinedButton(onPressed: paste, child: const Text('لصق')),
            const SizedBox(width: 8),
            Expanded(
                child:
                    FilledButton(onPressed: start, child: const Text('تنزيل'))),
          ]),
          Expanded(
            child: ListView.builder(
              itemCount: items.length,
              itemBuilder: (_, i) {
                final it = items[i];
                final status = it['status'] as String;
                final progress = it['progress'] as int;
                return ListTile(
                  title: Text(it['url'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${qualities[it['quality']]} • ${status == 'running' ? 'بينزل $progress%' : status == 'waiting' ? 'مستني دوره' : status == 'done' ? 'خلص ✅' : 'فشل: ${it['error']}'}'),
                      if (status == 'running')
                        LinearProgressIndicator(value: progress / 100),
                    ],
                  ),
                  trailing: status == 'failed'
                      ? IconButton(
                          icon: const Icon(Icons.refresh),
                          onPressed: () =>
                              channel.invokeMethod('retry', {'id': it['id']}),
                        )
                      : null,
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}