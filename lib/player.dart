import 'dart:convert';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'extras.dart';

/// Video links the user adds for one title (stored on this device).
class LinksSection extends StatefulWidget {
  final String id;
  const LinksSection(this.id, {super.key});
  @override
  State<LinksSection> createState() => _LinksState();
}

class _LinksState extends State<LinksSection> {
  List<List<String>> links = [], online = [];

  Future<void> fetchOnline() async {
    const url = String.fromEnvironment('SUPABASE_URL'), key = String.fromEnvironment('SUPABASE_ANON_KEY');
    if (url.isEmpty) return;
    try {
      final r = await http.get(Uri.parse('$url/rest/v1/links?select=name,url&item_key=eq.${widget.id}&order=name'),
          headers: {'apikey': key, 'Authorization': 'Bearer $key'});
      final l = [for (final x in jsonDecode(r.body) as List) <String>[x['name'], x['url']]];
      if (mounted) setState(() => online = l);
    } catch (_) {}
  }
  String get k => 'links_${widget.id}';

  @override
  void initState() {
    super.initState();
    fetchOnline();
    SharedPreferences.getInstance().then((p) {
      if (mounted) {
        setState(() => links = [for (final x in jsonDecode(p.getString(k) ?? '[]')) List<String>.from(x)]);
      }
    });
  }

  Future<void> save() async {
    setState(() {});
    (await SharedPreferences.getInstance()).setString(k, jsonEncode(links));
  }

  Future<void> add() async {
    final name = TextEditingController(), url = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Add link'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: InputDecoration(hintText: tr('Name (e.g. S1E1 1080p)'))),
          TextField(controller: url, keyboardType: TextInputType.url,
              decoration: const InputDecoration(hintText: 'https://.../video.mp4')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save'))],
      ),
    );
    final u = url.text.trim();
    if (ok != true || !(Uri.tryParse(u)?.scheme.startsWith('http') ?? false)) return;
    links.add([name.text.trim().isEmpty ? '${links.length + 1}' : name.text.trim(), u]);
    save();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final l in online)
          ListTile(
            leading: const Icon(Icons.play_circle_fill, size: 36),
            title: Text(l[0]),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerPage(l[1]))),
          ),
        for (var n = 0; n < links.length; n++)
          ListTile(
            leading: const Icon(Icons.play_circle_fill, size: 36),
            title: Text(links[n][0]),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerPage(links[n][1]))),
            trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () {
                  links.removeAt(n);
                  save();
                }),
          ),
        OutlinedButton.icon(onPressed: add, icon: const Icon(Icons.add_link), label: const Text('Add link')),
      ]);
}

class PlayerPage extends StatefulWidget {
  final String url;
  const PlayerPage(this.url, {super.key});
  @override
  State<PlayerPage> createState() => _PlayerState();
}

class _PlayerState extends State<PlayerPage> {
  late final v = VideoPlayerController.networkUrl(Uri.parse(widget.url));
  bool failed = false;
  SharedPreferences? p;
  String get k => 'pos_${widget.url}';

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    start();
  }

  Future<void> start() async {
    try {
      p = await SharedPreferences.getInstance();
      await v.initialize();
      await v.seekTo(Duration(seconds: p!.getInt(k) ?? 0));
      await v.play();
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    if (v.value.isInitialized) p?.setInt(k, v.value.position.inSeconds);
    v.dispose();
    SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  void skip(int s) => v.seekTo(v.value.position + Duration(seconds: s));
  String f(Duration d) => d.toString().split('.').first;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
        body: Center(
          child: failed
              ? const Text('Could not play this link.', style: TextStyle(color: Colors.white))
              : !v.value.isInitialized
                  ? const CircularProgressIndicator()
                  : ValueListenableBuilder(
                      valueListenable: v,
                      builder: (_, s, __) => Directionality(
                        textDirection: TextDirection.ltr,
                        child: Column(children: [
                          Expanded(child: Center(child: AspectRatio(aspectRatio: s.aspectRatio, child: VideoPlayer(v)))),
                          VideoProgressIndicator(v, allowScrubbing: true, padding: const EdgeInsets.all(8)),
                          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            IconButton(color: Colors.white, icon: const Icon(Icons.replay_10), onPressed: () => skip(-10)),
                            IconButton(color: Colors.white, iconSize: 40,
                                icon: Icon(s.isPlaying ? Icons.pause : Icons.play_arrow),
                                onPressed: () => s.isPlaying ? v.pause() : v.play()),
                            IconButton(color: Colors.white, icon: const Icon(Icons.forward_10), onPressed: () => skip(10)),
                            Text('${f(s.position)} / ${f(s.duration)}', style: const TextStyle(color: Colors.white)),
                          ]),
                        ]),
                      ),
                    ),
        ),
      );
}
