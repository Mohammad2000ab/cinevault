import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart' hide Text;
import 'extras.dart';
import 'player.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';

// ───────────── Theme / Designs ─────────────
class Design {
  final String name;
  final Color accent, darkBg, darkCard, lightBg, lightCard;
  const Design(this.name, this.accent, this.darkBg, this.darkCard, this.lightBg, this.lightCard);
}

const designs = <Design>[
  Design('Gold', Color(0xFFFFC107), Color(0xFF0A0A0A), Color(0xFF1A1A1A), Color(0xFFF7F6F0), Colors.white),
  Design('Royal Purple', Color(0xFF8B5CF6), Color(0xFF0B0A1A), Color(0xFF15142B), Color(0xFFF5F3FF), Colors.white),
  Design('Crimson', Color(0xFFE53935), Color(0xFF0D0808), Color(0xFF1E1212), Color(0xFFFFF5F5), Colors.white),
  Design('Ocean', Color(0xFF1E88E5), Color(0xFF08111A), Color(0xFF101E2C), Color(0xFFF1F7FD), Colors.white),
  Design('Emerald', Color(0xFF10B981), Color(0xFF07110D), Color(0xFF0F201A), Color(0xFFF0FBF6), Colors.white),
  Design('Amoled Cyan', Color(0xFF00E5FF), Color(0xFF000000), Color(0xFF121212), Color(0xFFF2FCFE), Colors.white),
  Design('Premium', Color(0xFFE3AC45), Color(0xFF0D0E13), Color(0xFF1A1C24), Color(0xFFEDECF0), Colors.white),
  Design('Neon Vault', Color(0xFF9D3CFF), Color(0xFF07030F), Color(0xFF170D28), Color(0xFFF4F2F6), Color(0xFFFFFFFF)),
  Design('Golden Cinema', Color(0xFFF0B232), Color(0xFF090704), Color(0xFF1C160C), Color(0xFFF4F2F6), Color(0xFFFFFFFF)),
  Design('Crystal White', Color(0xFF5B35D5), Color(0xFF0E0F14), Color(0xFF1B1C24), Color(0xFFEEEEF8), Color(0xFFFFFFFF)),
  Design('Crimson Night', Color(0xFFE50914), Color(0xFF090203), Color(0xFF1B090B), Color(0xFFF4F2F6), Color(0xFFFFFFFF)),
  Design('Ocean Depth', Color(0xFF1E9BFF), Color(0xFF020C1C), Color(0xFF0A1C38), Color(0xFFF4F2F6), Color(0xFFFFFFFF)),
  Design('Emerald Luxe', Color(0xFF14C98B), Color(0xFF020D0A), Color(0xFF0A211A), Color(0xFFF4F2F6), Color(0xFFFFFFFF)),
  Design('Imperial White', Color(0xFFB8801F), Color(0xFF0E0F14), Color(0xFF1B1C24), Color(0xFFF5F1EA), Color(0xFFFFFFFF)),
  Design('Persian Heritage', Color(0xFFE5A93C), Color(0xFF0C0905), Color(0xFF1D150A), Color(0xFFF4F2F6), Color(0xFFFFFFFF)),
  Design('Romantic Dreams', Color(0xFFEC3F7A), Color(0xFF12040A), Color(0xFF2A0D18), Color(0xFFF4F2F6), Color(0xFFFFFFFF)),
  Design('Modern Vision', Color(0xFF7B2FFF), Color(0xFF06040D), Color(0xFF161125), Color(0xFFF4F2F6), Color(0xFFFFFFFF)),
  Design('Action White', Color(0xFFE3141E), Color(0xFF0E0F14), Color(0xFF1B1C24), Color(0xFFEFF0F3), Color(0xFFFFFFFF)),
];

ThemeData buildTheme(Design d, bool dark) {
  final base = dark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
  final onAcc = ThemeData.estimateBrightnessForColor(d.accent) == Brightness.light ? Colors.black : Colors.white;
  final bg = dark ? d.darkBg : d.lightBg;
  return base.copyWith(
    scaffoldBackgroundColor: bg,
    cardColor: dark ? d.darkCard : d.lightCard,
    colorScheme: base.colorScheme.copyWith(primary: d.accent, onPrimary: onAcc, secondary: d.accent),
    appBarTheme: AppBarTheme(
        backgroundColor: bg, elevation: 0, foregroundColor: dark ? Colors.white : Colors.black),
  );
}

class ThemeCtl extends ChangeNotifier {
  int mode = 1; // 0 system, 1 dark, 2 light
  int design = 0;
  int skin = 0;
  void setSkin(int v) {
    skin = v;
    store.p.setInt('skin', v);
    set(d: skins[v].palette);
    final l = skins[v].light;
    if (l != null) set(m: l ? 2 : 1);
  }

  void set({int? m, int? d}) {
    if (m != null) mode = m;
    if (d != null) design = d;
    store.p.setInt('mode', mode);
    store.p.setInt('design', design);
    notifyListeners();
  }
}

final tctl = ThemeCtl();

extension Ctx on BuildContext {
  ThemeData get th => Theme.of(this);
  Color get acc => th.colorScheme.primary;
  Color get onAcc => th.colorScheme.onPrimary;
  Color get crd => th.cardColor;
  Color get sub => th.brightness == Brightness.dark ? Colors.white60 : Colors.black54;
}

// ───────────── Models ─────────────
const genreNames = <int, String>{
  28: 'Action', 12: 'Adventure', 16: 'Animation', 35: 'Comedy', 80: 'Crime', 99: 'Documentary',
  18: 'Drama', 10751: 'Family', 14: 'Fantasy', 36: 'History', 27: 'Horror', 10402: 'Music',
  9648: 'Mystery', 10749: 'Romance', 878: 'Sci-Fi', 53: 'Thriller', 10752: 'War', 37: 'Western',
  10759: 'Action & Adventure', 10765: 'Sci-Fi & Fantasy', 10762: 'Kids', 10763: 'News',
  10764: 'Reality', 10766: 'Soap', 10767: 'Talk', 10768: 'War & Politics',
};

class Item {
  final int id;
  final String type, title, overview, date;
  final String? poster, backdrop;
  final double rating;
  final List<int> genreIds;
  Item(this.id, this.type, this.title, this.poster, this.backdrop, this.overview, this.date,
      this.rating, this.genreIds);
  String get key => '${type == 'movie' ? 'm' : 't'}$id';
  bool get isMovie => type == 'movie';
  String get year => date.length >= 4 ? date.substring(0, 4) : '';
  String get genresText => genreIds.map((g) => genreNames[g]).whereType<String>().take(3).join(' · ');

  factory Item.fromJson(Map<String, dynamic> j, String? forced) => Item(
        j['id'] as int,
        forced ?? (j['media_type'] ?? 'movie') as String,
        (j['title'] ?? j['name'] ?? '') as String,
        j['poster_path'] as String?,
        j['backdrop_path'] as String?,
        (j['overview'] ?? '') as String,
        (j['release_date'] ?? j['first_air_date'] ?? '') as String,
        ((j['vote_average'] ?? 0) as num).toDouble(),
        List<int>.from(j['genre_ids'] ?? <int>[]),
      );

  factory Item.fromMap(Map m) => Item(m['id'] as int, m['type'] as String, m['title'] as String,
      m['poster'] as String?, m['backdrop'] as String?, (m['overview'] ?? '') as String,
      (m['date'] ?? '') as String, ((m['rating'] ?? 0) as num).toDouble(), <int>[]);

  Map<String, dynamic> toMap() => {
        'id': id, 'type': type, 'title': title, 'poster': poster, 'backdrop': backdrop,
        'overview': overview, 'date': date, 'rating': rating,
      };
}

class Ep {
  final int id, season, number;
  final String name, airdate, overview;
  final String? still;
  Ep(this.id, this.season, this.number, this.name, this.airdate, this.overview, this.still);
  factory Ep.fromJson(Map<String, dynamic> j) => Ep(
        j['id'] as int,
        (j['season_number'] ?? 0) as int,
        (j['episode_number'] ?? 0) as int,
        (j['name'] ?? '') as String,
        (j['air_date'] ?? '') as String,
        (j['overview'] ?? '') as String,
        j['still_path'] as String?,
      );
}

class Up {
  final Item it;
  final Ep ep;
  Up(this.it, this.ep);
}

class Genre {
  final String name;
  final int movie, tv;
  final IconData icon;
  final Color color;
  const Genre(this.name, this.movie, this.tv, this.icon, this.color);
}

const genres = <Genre>[
  Genre('Action', 28, 10759, Icons.flash_on, Color(0xFFE65100)),
  Genre('Drama', 18, 18, Icons.theater_comedy, Color(0xFF6A1B9A)),
  Genre('Comedy', 35, 35, Icons.emoji_emotions, Color(0xFFF9A825)),
  Genre('Sci-Fi', 878, 10765, Icons.rocket_launch, Color(0xFF1565C0)),
  Genre('Thriller', 53, 9648, Icons.psychology, Color(0xFF455A64)),
  Genre('Fantasy', 14, 10765, Icons.auto_awesome, Color(0xFF00897B)),
  Genre('Horror', 27, 9648, Icons.nightlight_round, Color(0xFFB71C1C)),
  Genre('Animation', 16, 16, Icons.child_care, Color(0xFFD81B60)),
  Genre('Romance', 10749, 18, Icons.favorite, Color(0xFFC2185B)),
];

// ───────────── Helpers ─────────────
String ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String fmtDate(String a) {
  if (a.isEmpty) return 'TBA';
  final d = DateTime.tryParse(a);
  if (d == null) return a;
  return '${_months[d.month - 1]} ${d.day}, ${d.year}';
}

int daysUntil(String a) {
  final d = DateTime.tryParse(a);
  if (d == null) return 9999;
  final n = DateTime.now();
  return d.difference(DateTime(n.year, n.month, n.day)).inDays;
}

String untilText(String a) {
  final n = daysUntil(a);
  if (n == 0) return 'Today';
  if (n == 1) return 'Tomorrow';
  if (n < 0) return 'Aired';
  return 'in $n days';
}

String? img(String? p, [String size = 'w342']) =>
    p == null ? null : 'https://image.tmdb.org/t/p/$size$p';

// ───────────── API (TMDB) ─────────────
class Api {
  static String key = const String.fromEnvironment('TMDB_KEY');
  static final _cache = <String, Future<dynamic>>{};
  static final _lc = <String, Future<List<Item>>>{};
  static final _gc = <String, Future<List<Item>>>{};
  static final _ec = <int, Future<List<Ep>>>{};

  static void reset() {
    _cache.clear();
    _lc.clear();
    _gc.clear();
    _ec.clear();
  }

  static Future<dynamic> get(String path, [Map<String, String>? q]) {
    final params = <String, String>{'api_key': key, 'language': L.i.tmdb, ...?q};
    final uri = Uri.https('api.themoviedb.org', '/3$path', params);
    final k = uri.toString();
    final c = _cache[k];
    if (c != null) return c;
    final f = () async {
      try {
        final r = await http.get(uri).timeout(const Duration(seconds: 20));
        if (r.statusCode == 401) throw Exception('Invalid API key');
        if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
        return jsonDecode(r.body);
      } catch (e) {
        _cache.remove(k);
        rethrow;
      }
    }();
    _cache[k] = f;
    return f;
  }

  static Future<List<Item>> list(String path, {String? type, Map<String, String>? q}) {
    final k = '$path${q ?? ''}$type';
    final c = _lc[k];
    if (c != null) return c;
    final f = () async {
      try {
        final d = await get(path, q);
        return (d['results'] as List)
            .map((e) => Item.fromJson(e, type))
            .where((i) => i.type == 'movie' || i.type == 'tv')
            .toList();
      } catch (e) {
        _lc.remove(k);
        rethrow;
      }
    }();
    _lc[k] = f;
    return f;
  }

  static Future<List<Item>> genre(Genre g) {
    final c = _gc[g.name];
    if (c != null) return c;
    final f = () async {
      try {
        final a = await list('/discover/movie',
            type: 'movie', q: {'with_genres': '${g.movie}', 'sort_by': 'popularity.desc'});
        final b = await list('/discover/tv',
            type: 'tv', q: {'with_genres': '${g.tv}', 'sort_by': 'popularity.desc'});
        final out = <Item>[];
        for (int i = 0; i < (a.length > b.length ? a.length : b.length); i++) {
          if (i < a.length) out.add(a[i]);
          if (i < b.length) out.add(b[i]);
        }
        return out;
      } catch (e) {
        _gc.remove(g.name);
        rethrow;
      }
    }();
    _gc[g.name] = f;
    return f;
  }

  static Future<List<Item>> search(String q) =>
      list('/search/multi', q: {'query': q, 'include_adult': 'false'});

  static Future<Map<String, dynamic>> detail(Item i) async => Map<String, dynamic>.from(
      await get('/${i.type}/${i.id}', {'append_to_response': 'videos,credits'}));

  static String? trailerKey(Map<String, dynamic> d) {
    final v = ((d['videos']?['results']) as List?) ?? [];
    final yt = v.where((e) => e['site'] == 'YouTube').toList();
    final tr = yt.where((e) => e['type'] == 'Trailer').toList();
    if (tr.isNotEmpty) return tr.first['key'] as String?;
    if (yt.isNotEmpty) return yt.first['key'] as String?;
    return null;
  }

  static Future<List<Ep>> episodes(int tvId) {
    final c = _ec[tvId];
    if (c != null) return c;
    final f = () async {
      try {
        final d = await get('/tv/$tvId');
        final seasons = (d['seasons'] as List).where((s) => ((s['season_number'] ?? 0) as int) > 0).toList();
        final res = await Future.wait(
            seasons.map((s) => get('/tv/$tvId/season/${s['season_number']}')).toList());
        final out = <Ep>[];
        for (final r in res) {
          for (final e in (r['episodes'] as List)) {
            out.add(Ep.fromJson(e));
          }
        }
        out.sort((a, b) => a.season != b.season ? a.season.compareTo(b.season) : a.number.compareTo(b.number));
        return out;
      } catch (e) {
        _ec.remove(tvId);
        rethrow;
      }
    }();
    _ec[tvId] = f;
    return f;
  }

  static Future<List<Up>> upcoming(List<Item> items) async {
    final today = ymd(DateTime.now());
    final out = <Up>[];
    await Future.wait(items.map((it) async {
      try {
        final eps = await episodes(it.id);
        Ep? nx;
        for (final e in eps) {
          if (e.airdate.isNotEmpty &&
              e.airdate.compareTo(today) >= 0 &&
              (nx == null || e.airdate.compareTo(nx.airdate) < 0)) {
            nx = e;
          }
        }
        if (nx != null) out.add(Up(it, nx));
      } catch (_) {}
    }).toList());
    out.sort((a, b) => a.ep.airdate.compareTo(b.ep.airdate));
    return out;
  }
}

// ───────────── Notifications (local, no server) ─────────────
class Plan {
  final DateTime when;
  final String title, body;
  final int id;
  Plan(this.when, this.title, this.body, this.id);
}

class Notifs {
  static final _p = FlutterLocalNotificationsPlugin();
  static bool ready = false;
  static Timer? _t;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'episodes',
      'New episodes',
      channelDescription: 'Reminders for new episodes of your shows',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  static Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      await _p.initialize(const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      ready = true;
    } catch (_) {
      ready = false;
    }
  }

  static Future<bool> askPermission() async {
    try {
      final a = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return (await a?.requestNotificationsPermission()) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> test() async {
    if (!ready) return;
    await _p.show(999999, 'CineVault', 'Notifications are working ✓', _details);
  }

  static void requestRefresh() {
    _t?.cancel();
    _t = Timer(const Duration(seconds: 2), () {
      refresh();
    });
  }

  static Future<int> refresh() async {
    if (!ready) return 0;
    try {
      await _p.cancelAll();
      if (!store.notifOn) return 0;
      final shows = store
          .items(type: 'tv')
          .where((i) => store.status(i) == 'watching' || store.status(i) == 'watchlist')
          .toList();
      final now = DateTime.now();
      final today = ymd(now);
      final offsets = store.notifBefore == 0 ? [0] : (store.notifBefore == 1 ? [1] : [1, 0]);
      final plans = <Plan>[];
      for (final it in shows) {
        try {
          final eps = await Api.episodes(it.id);
          final fut = eps.where((e) => e.airdate.isNotEmpty && e.airdate.compareTo(today) >= 0).take(4);
          for (final e in fut) {
            final d = DateTime.tryParse(e.airdate);
            if (d == null) continue;
            for (final off in offsets) {
              final when = DateTime(d.year, d.month, d.day - off, store.notifHour, 0);
              if (!when.isAfter(now)) continue;
              final code = 'S${e.season}E${e.number}';
              plans.add(Plan(
                when,
                off == 0 ? '${it.title} · new episode today' : '${it.title} · new episode tomorrow',
                '$code · ${e.name}',
                (e.id * 2 + (off == 0 ? 0 : 1)) % 2147483647,
              ));
            }
          }
        } catch (_) {}
      }
      plans.sort((a, b) => a.when.compareTo(b.when));
      var n = 0;
      for (final pl in plans.take(60)) {
        await _p.zonedSchedule(
          pl.id,
          pl.title,
          pl.body,
          tz.TZDateTime.from(pl.when, tz.UTC),
          _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
        n++;
      }
      return n;
    } catch (_) {
      return 0;
    }
  }
}

// ───────────── Store ─────────────
class Store extends ChangeNotifier {
  late SharedPreferences p;
  Map<String, dynamic> lib = {};
  Map<String, dynamic> cols = {};
  String name = 'Mohammad';
  bool notifOn = false;
  int notifHour = 9;
  int notifBefore = 0; // 0 same day, 1 day before, 2 both

  Map<String, dynamic> _dec(String? s) =>
      s == null ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(s));

  Future<void> load() async {
    p = await SharedPreferences.getInstance();
    lib = _dec(p.getString('lib'));
    cols = _dec(p.getString('cols'));
    name = p.getString('name') ?? 'Mohammad';
    tctl.mode = p.getInt('mode') ?? 1;
    tctl.design = p.getInt('design') ?? 0;
    notifOn = p.getBool('nOn') ?? false;
    notifHour = p.getInt('nHour') ?? 9;
    notifBefore = p.getInt('nBefore') ?? 0;
    final k = p.getString('tmdb');
    if (Api.key.isEmpty && k != null) Api.key = k;
  }

  void _save() {
    p.setString('lib', jsonEncode(lib));
    p.setString('cols', jsonEncode(cols));
    notifyListeners();
    Notifs.requestRefresh();
  }

  void setNotif({bool? on, int? hour, int? before}) {
    if (on != null) notifOn = on;
    if (hour != null) notifHour = hour;
    if (before != null) notifBefore = before;
    p.setBool('nOn', notifOn);
    p.setInt('nHour', notifHour);
    p.setInt('nBefore', notifBefore);
    notifyListeners();
    Notifs.requestRefresh();
  }

  void setName(String n) {
    name = n;
    p.setString('name', n);
    notifyListeners();
  }

  void setKey(String k) {
    Api.key = k.trim();
    Api.reset();
    p.setString('tmdb', Api.key);
    notifyListeners();
  }

  String? status(Item it) => lib[it.key]?['status'] as String?;

  void setStatus(Item it, String? s) {
    if (s == null) {
      lib.remove(it.key);
    } else {
      final e = lib[it.key];
      if (e == null) {
        lib[it.key] = {'item': it.toMap(), 'status': s, 'watched': <int>[]};
      } else {
        e['status'] = s;
      }
    }
    _save();
  }

  Set<int> watchedEps(Item it) {
    final l = lib[it.key]?['watched'] as List?;
    return l == null ? <int>{} : l.map((e) => e as int).toSet();
  }

  void _ensure(Item it) {
    if (lib[it.key] == null) {
      lib[it.key] = {'item': it.toMap(), 'status': 'watching', 'watched': <int>[]};
    } else if (lib[it.key]['status'] == 'watchlist') {
      lib[it.key]['status'] = 'watching';
    }
  }

  void toggleEp(Item it, int epId) {
    _ensure(it);
    final w = watchedEps(it);
    w.contains(epId) ? w.remove(epId) : w.add(epId);
    lib[it.key]['watched'] = w.toList();
    _save();
  }

  void markEps(Item it, Iterable<int> ids) {
    _ensure(it);
    final w = watchedEps(it)..addAll(ids);
    lib[it.key]['watched'] = w.toList();
    _save();
  }

  List<Item> items({String? type, String? status}) => lib.values
      .where((v) => (type == null || v['item']['type'] == type) && (status == null || v['status'] == status))
      .map((v) => Item.fromMap(v['item']))
      .toList()
      .reversed
      .toList();

  int get episodesWatched => lib.values.fold(0, (a, v) => a + ((v['watched'] as List?)?.length ?? 0));
  int get moviesWatched => items(type: 'movie', status: 'watched').length;
  int get showsCount => items(type: 'tv').length;

  void createCol(String n) {
    if (n.isEmpty || cols.containsKey(n)) return;
    cols[n] = <dynamic>[];
    _save();
  }

  void deleteCol(String n) {
    cols.remove(n);
    _save();
  }

  bool inCol(String n, Item it) =>
      (cols[n] as List).any((m) => m['id'] == it.id && m['type'] == it.type);

  void toggleInCol(String n, Item it) {
    final l = cols[n] as List;
    final i = l.indexWhere((m) => m['id'] == it.id && m['type'] == it.type);
    i >= 0 ? l.removeAt(i) : l.add(it.toMap());
    _save();
  }

  List<Item> colItems(String n) => (cols[n] as List).map((m) => Item.fromMap(m)).toList();

  void clearAll() {
    lib = {};
    cols = {};
    _save();
  }
}

final store = Store();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await store.load();
  await Notifs.init();
  Notifs.requestRefresh();
  await L.i.init();
  tctl.skin = store.p.getInt('skin') ?? 5;
  if (store.p.getInt('skin') == null) {
    tctl.design = 6;
    tctl.mode = 2;
  }
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([tctl, L.i]),
        builder: (c, _) => MaterialApp(
          title: 'CineVault',
          debugShowCheckedModeBanner: false,
          theme: applySkin(buildTheme(designs[tctl.design], false), tctl.skin),
          darkTheme: applySkin(buildTheme(designs[tctl.design], true), tctl.skin),
          themeMode: const [ThemeMode.system, ThemeMode.dark, ThemeMode.light][tctl.mode],
          builder: (c, child) => LangScope(
            child: Directionality(
              textDirection: L.i.rtl ? TextDirection.rtl : TextDirection.ltr,
              child: Stack(children: [child!, Positioned.fill(child: Ambient(tctl.skin, key: ValueKey(tctl.skin)))]),
            ),
          ),
          home: const Root(),
        ),
      );
}

class Root extends StatelessWidget {
  const Root({super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (c, _) => Api.key.isEmpty ? const SetupPage() : const Shell(),
      );
}

// ───────────── Common widgets ─────────────
Widget posterImg(BuildContext c, String? path, {double? w, double? h, String size = 'w342', double? r}) {
  final u = img(path, size);
  Widget ph() => Container(
      width: w, height: h, color: c.crd, alignment: Alignment.center,
      child: Icon(Icons.movie_outlined, color: c.sub));
  return ClipRRect(
    borderRadius: BorderRadius.circular(r ?? skins[tctl.skin].radius),
    child: u == null
        ? ph()
        : Image.network(u, width: w, height: h, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => ph(),
            loadingBuilder: (_, child, p) => p == null ? child : ph()),
  );
}

Widget darkIfPremium(Widget page) =>
    tctl.skin == 5 ? Theme(data: applySkin(buildTheme(designs[6], true), 5), child: page) : page;

void openItem(BuildContext c, Item it) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => darkIfPremium(DetailsPage(it: it))));

Widget errBox(BuildContext c, Object? e) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
            'Could not load data.\n${e.toString().replaceFirst('Exception: ', '')}\nCheck your API key / internet (VPN may be needed).',
            textAlign: TextAlign.center, style: TextStyle(color: c.sub)),
      ),
    );

Widget sectionHead(BuildContext c, String t, {String? action, VoidCallback? onTap}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      child: Row(children: [
        if (tctl.skin >= 5) ...[Icon(Icons.star_rounded, color: c.acc), const SizedBox(width: 6)],
        Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const Spacer(),
        if (action != null)
          GestureDetector(
              onTap: onTap, child: Text(action, style: TextStyle(color: c.acc, fontWeight: FontWeight.w600))),
      ]),
    );

class PosterCell extends StatelessWidget {
  final Item it;
  final double w;
  const PosterCell(this.it, {super.key, required this.w});
  @override
  Widget build(BuildContext context) => Fx(
        skin: tctl.skin,
        onTap: () => openItem(context, it),
        child: SizedBox(
          width: w,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stack(children: [
              Container(
                foregroundDecoration: tctl.skin >= 5
                    ? BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: skins[tctl.skin].a, width: 1.5))
                    : null,
                child: posterImg(context, it.poster, w: w, h: w * 1.5),
              ),
              Positioned(
                top: 6, left: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(6)),
                  child: Text(it.isMovie ? 'MOVIE' : 'SHOW',
                      style: TextStyle(color: context.acc, fontSize: 9, fontWeight: FontWeight.bold)),
                ),
              ),
              if (it.rating > 0)
                Positioned(
                  bottom: 6, right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(6)),
                    child: Text('★ ${it.rating.toStringAsFixed(1)}',
                        style: const TextStyle(color: Colors.white, fontSize: 10)),
                  ),
                ),
            ]),
            const SizedBox(height: 4),
            Text(it.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}

class PosterRow extends StatelessWidget {
  final Future<List<Item>> f;
  const PosterRow(this.f, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 108 * 1.5 + 30,
        child: FutureBuilder<List<Item>>(
          future: f,
          builder: (c, s) {
            if (s.hasError) return errBox(c, s.error);
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            return ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: s.data!.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => PosterCell(s.data![i], w: 108),
            );
          },
        ),
      );
}

class ItemGrid extends StatelessWidget {
  final List<Item> items;
  const ItemGrid(this.items, {super.key});
  @override
  Widget build(BuildContext context) => GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3, childAspectRatio: 0.55, crossAxisSpacing: 10, mainAxisSpacing: 10),
        itemCount: items.length,
        itemBuilder: (c, i) => LayoutBuilder(builder: (c, k) => PosterCell(items[i], w: k.maxWidth)),
      );
}

class ListPage extends StatelessWidget {
  final String title;
  final Future<List<Item>> f;
  const ListPage(this.title, this.f, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: FutureBuilder<List<Item>>(
          future: f,
          builder: (c, s) {
            if (s.hasError) return errBox(c, s.error);
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            return ItemGrid(s.data!);
          },
        ),
      );
}

Future<void> playTrailer(BuildContext c, Item it) async {
  final m = ScaffoldMessenger.of(c);
  try {
    final d = await Api.detail(it);
    final k = Api.trailerKey(d);
    if (k == null) {
      m.showSnackBar(const SnackBar(content: Text('No trailer available')));
      return;
    }
    await launchUrl(Uri.parse('https://www.youtube.com/watch?v=$k'), mode: LaunchMode.externalApplication);
  } catch (e) {
    m.showSnackBar(const SnackBar(content: Text('Could not load trailer')));
  }
}

Future<String?> askName(BuildContext c, String title, [String initial = '']) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctl, autofocus: true),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: const Text('OK')),
      ],
    ),
  );
}

void addToCollection(BuildContext context, Item it) {
  showModalBottomSheet(
    context: context,
    backgroundColor: context.crd,
    builder: (_) => AnimatedBuilder(
      animation: store,
      builder: (c, _) => ListView(children: [
        ListTile(
          leading: Icon(Icons.add_circle, color: c.acc),
          title: const Text('New collection'),
          onTap: () async {
            final n = await askName(c, 'Collection name');
            if (n != null && n.isNotEmpty) {
              store.createCol(n);
              store.toggleInCol(n, it);
            }
          },
        ),
        for (final n in store.cols.keys)
          CheckboxListTile(
            activeColor: c.acc,
            checkColor: c.onAcc,
            value: store.inCol(n, it),
            title: Text(n),
            onChanged: (_) => store.toggleInCol(n, it),
          ),
      ]),
    ),
  );
}

// ───────────── Setup ─────────────
class SetupPage extends StatefulWidget {
  const SetupPage({super.key});
  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final ctl = TextEditingController();
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const SizedBox(height: 30),
            Icon(Icons.movie_filter, size: 64, color: context.acc),
            const SizedBox(height: 12),
            const Text('Welcome to CineVault',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
            const SizedBox(height: 20),
            Text(
                'To load all movies & TV shows, paste your free TMDB API key (v3 auth).\n\n1. Create a free account on themoviedb.org\n2. Settings > API > request a key (Developer)\n3. Copy "API Key" and paste it below.',
                style: TextStyle(color: context.sub, height: 1.5)),
            const SizedBox(height: 20),
            TextField(
              controller: ctl,
              decoration: InputDecoration(
                  hintText: tr('TMDB API key'), filled: true, fillColor: context.crd,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: FilledButton(
                  onPressed: () {
                    if (ctl.text.trim().isNotEmpty) store.setKey(ctl.text);
                  },
                  child: const Text('Continue')),
            ),
          ]),
        ),
      );
}

// ───────────── Shell ─────────────
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int i = 0;

  Widget nav(int idx, IconData ic, String l) => Expanded(
        child: InkWell(
          onTap: () => setState(() => i = idx),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(ic, color: i == idx ? context.acc : context.sub),
            Text(l, style: TextStyle(fontSize: 10, color: i == idx ? context.acc : context.sub)),
          ]),
        ),
      );

  Widget premiumBar() {
    Widget item(int n, IconData ic, String l) => Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => i = n),
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutBack,
                width: 62, height: 62,
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: i == n ? skinGrad(tctl.skin) : null),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(ic, color: i == n ? (skins[tctl.skin].a.computeLuminance() > .3 ? Colors.black : Colors.white) : null),
                  Text(l, maxLines: 1, style: TextStyle(fontSize: 10, color: i == n ? (skins[tctl.skin].a.computeLuminance() > .3 ? Colors.black : Colors.white) : null)),
                ]),
              ),
            ),
          ),
        );
    return SafeArea(
      child: Container(
        height: 74,
        margin: const EdgeInsets.fromLTRB(10, 4, 10, 8),
        decoration: BoxDecoration(
            color: context.crd,
            borderRadius: BorderRadius.circular(34),
            border: Border.all(color: context.acc, width: 1.5),
            boxShadow: [BoxShadow(color: context.acc.withOpacity(.35), blurRadius: 18)]),
        child: Row(children: [
          item(0, Icons.home_outlined, 'Home'),
          item(1, Icons.video_library_outlined, 'Library'),
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => darkIfPremium(const SearchPage()))),
            child: Container(
              width: 60, height: 60,
              decoration: BoxDecoration(
                  color: const Color(0xFF12131A), shape: BoxShape.circle,
                  border: Border.all(color: context.acc, width: 2)),
              child: const Icon(Icons.search, color: Colors.white, size: 30),
            ),
          ),
          item(2, Icons.explore_outlined, 'Discover'),
          item(3, Icons.person_outline, 'Profile'),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: IndexedStack(index: i, children: [
            HomePage(go: (n) => setState(() => i = n)),
            const MyShowsPage(),
            const DiscoverPage(),
            const ProfilePage(),
          ]),
        ),
        bottomNavigationBar: tctl.skin >= 5 ? premiumBar() : Container(
          margin: EdgeInsets.all(tctl.skin == 3 ? 10 : 0),
          decoration: BoxDecoration(
              color: context.crd,
              borderRadius: BorderRadius.circular(tctl.skin == 3 ? 32 : 0),
              border: Border.all(color: tctl.skin == 1 || tctl.skin == 4 ? context.acc : context.sub.withOpacity(0.2))),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 62,
              child: Row(children: [
                nav(0, Icons.home_rounded, 'Home'),
                nav(1, Icons.live_tv, 'My Shows'),
                Expanded(
                  child: Center(
                    child: GestureDetector(
                      onTap: () => Navigator.push(
                          context, MaterialPageRoute(builder: (_) => darkIfPremium(const SearchPage()))),
                      child: Container(
                        width: 50, height: 50,
                        decoration: BoxDecoration(color: context.acc, borderRadius: BorderRadius.circular(skins[tctl.skin].radius)),
                        child: Icon(Icons.add, color: context.onAcc, size: 30),
                      ),
                    ),
                  ),
                ),
                nav(2, Icons.explore, 'Discover'),
                nav(3, Icons.person, 'Profile'),
              ]),
            ),
          ),
        ),
      );
}

// ───────────── Home ─────────────
class HomePage extends StatelessWidget {
  final void Function(int) go;
  const HomePage({super.key, required this.go});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (c, _) {
          final watching = store.items(type: 'tv', status: 'watching');
          return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(children: [
                Container(
                  width: 38, height: 38,
                  decoration: BoxDecoration(color: c.acc, borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.play_arrow_rounded, color: c.onAcc, size: 28),
                ),
                const SizedBox(width: 10),
                Text(tctl.skin >= 5 ? 'Cine' : 'CINE', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                Text(tctl.skin >= 5 ? 'Vault' : 'VAULT', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: c.acc)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => darkIfPremium(const SearchPage()))),
                ),
              ]),
            ),
            const HeroCarousel(),
            sectionHead(c, 'Continue Watching', action: 'See all', onTap: () => go(1)),
            if (watching.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('Follow a show to see your next episodes here.', style: TextStyle(color: c.sub)),
              ),
            for (final it in watching.take(3))
              Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: WatchNextTile(it)),
            sectionHead(c, 'Upcoming Episodes'),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: UpcomingList(limit: 4)),
            sectionHead(c, 'Trending Shows', action: 'See all',
                onTap: () => Navigator.push(c, MaterialPageRoute(
                    builder: (_) => ListPage('Trending Shows', Api.list('/trending/tv/week', type: 'tv'))))),
            PosterRow(Api.list('/trending/tv/week', type: 'tv')),
            sectionHead(c, 'Trending Movies', action: 'See all',
                onTap: () => Navigator.push(c, MaterialPageRoute(
                    builder: (_) => ListPage('Trending Movies', Api.list('/trending/movie/week', type: 'movie'))))),
            PosterRow(Api.list('/trending/movie/week', type: 'movie')),
          ]);
        },
      );
}

class HeroCarousel extends StatefulWidget {
  const HeroCarousel({super.key});
  @override
  State<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<HeroCarousel> {
  final pc = PageController(viewportFraction: tctl.skin >= 5 ? 1 : 0.92);
  @override
  Widget build(BuildContext context) => SizedBox(
        height: tctl.skin >= 5 ? 340 : 220,
        child: FutureBuilder<List<Item>>(
          future: Api.list('/trending/all/week'),
          builder: (c, s) {
            if (s.hasError) return errBox(c, s.error);
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final l = s.data!.where((e) => e.backdrop != null).take(6).toList();
            return PageView.builder(
              controller: pc,
              itemCount: l.length,
              itemBuilder: (c, i) {
                final it = l[i];
                return GestureDetector(
                  onTap: () => openItem(c, it),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    child: CustomPaint(
                      foregroundPainter: tctl.skin >= 5 ? HeroEdge(tctl.skin) : null,
                      child: ClipPath(
                      clipper: tctl.skin >= 5 ? HeroClip(skins[tctl.skin].shape) : null,
                      child: ClipRRect(
                      borderRadius: BorderRadius.circular(tctl.skin >= 5 ? 0 : 18),
                      child: Stack(fit: StackFit.expand, children: [
                        Image.network(img(it.backdrop, 'w780')!, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(color: c.crd)),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                                begin: Alignment.topCenter, end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Colors.black87]),
                          ),
                        ),
                        Positioned(
                          left: 20, right: 20, bottom: tctl.skin >= 5 ? 46 : 12,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(it.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
                            Text('${it.isMovie ? 'Movie' : 'TV Show'} · ${it.year} · ★ ${it.rating.toStringAsFixed(1)}',
                                style: const TextStyle(color: Colors.white70, fontSize: 12)),
                            const SizedBox(height: 8),
                            FilledButton.icon(
                              onPressed: () => playTrailer(c, it),
                              icon: const Icon(Icons.play_arrow),
                              label: const Text('Watch Trailer'),
                            ),
                          ]),
                        ),
                      ]),
                    ),
                    ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      );
}

// ───────────── Watch next / Upcoming ─────────────
class WatchNextTile extends StatelessWidget {
  final Item it;
  const WatchNextTile(this.it, {super.key});
  @override
  Widget build(BuildContext context) {
    final today = ymd(DateTime.now());
    return FutureBuilder<List<Ep>>(
      future: Api.episodes(it.id),
      builder: (c, s) {
        final eps = s.data ?? <Ep>[];
        final aired = eps.where((e) => e.airdate.isNotEmpty && e.airdate.compareTo(today) <= 0).toList();
        final w = store.watchedEps(it);
        Ep? n;
        for (final e in aired) {
          if (!w.contains(e.id)) {
            n = e;
            break;
          }
        }
        Ep? fut;
        for (final e in eps) {
          if (e.airdate.isNotEmpty && e.airdate.compareTo(today) > 0) {
            fut = e;
            break;
          }
        }
        final done = aired.where((e) => w.contains(e.id)).length;
        String two(int x) => x.toString().padLeft(2, '0');
        return GestureDetector(
          onTap: () => openItem(context, it),
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: c.crd, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              posterImg(c, it.poster, w: 64, h: 96),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(it.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  if (s.hasError)
                    const Text('Network error', style: TextStyle(color: Colors.redAccent))
                  else if (!s.hasData)
                    Text('Loading...', style: TextStyle(color: c.sub))
                  else if (n != null) ...[
                    Text('S${two(n.season)} | E${two(n.number)}',
                        style: TextStyle(color: c.acc, fontWeight: FontWeight.bold)),
                    Text(n.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.sub)),
                  ] else ...[
                    const Text('Up to date ✓', style: TextStyle(color: Colors.greenAccent)),
                    if (fut != null)
                      Text('Next: S${two(fut.season)}E${two(fut.number)} · ${untilText(fut.airdate)}',
                          style: TextStyle(color: c.sub, fontSize: 12)),
                  ],
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                      value: aired.isEmpty ? 0 : done / aired.length,
                      color: c.acc, backgroundColor: c.sub.withOpacity(0.2)),
                  const SizedBox(height: 2),
                  Text('$done / ${aired.length} episodes', style: TextStyle(fontSize: 11, color: c.sub)),
                ]),
              ),
              if (n != null)
                IconButton(
                  iconSize: 38,
                  color: c.acc,
                  icon: const Icon(Icons.check_circle_outline),
                  onPressed: () => store.toggleEp(it, n!.id),
                ),
            ]),
          ),
        );
      },
    );
  }
}

class UpcomingList extends StatelessWidget {
  final int? limit;
  const UpcomingList({super.key, this.limit});
  @override
  Widget build(BuildContext context) {
    final items = store.items(type: 'tv');
    if (items.isEmpty) {
      return Text('Follow shows to see when new episodes air.', style: TextStyle(color: context.sub));
    }
    return FutureBuilder<List<Up>>(
      future: Api.upcoming(items),
      builder: (c, s) {
        if (!s.hasData) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
        var l = s.data!;
        if (l.isEmpty) return Text('No upcoming episodes announced yet.', style: TextStyle(color: c.sub));
        if (limit != null) l = l.take(limit!).toList();
        return Column(children: [
          for (final u in l)
            GestureDetector(
              onTap: () => openItem(c, u.it),
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: c.crd, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  posterImg(c, u.it.poster, w: 46, h: 68),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(u.it.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('S${u.ep.season} E${u.ep.number} · ${u.ep.name}',
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.sub, fontSize: 12)),
                      Text(fmtDate(u.ep.airdate), style: TextStyle(color: c.sub, fontSize: 12)),
                    ]),
                  ),
                  Text(untilText(u.ep.airdate),
                      style: TextStyle(color: c.acc, fontWeight: FontWeight.w800)),
                ]),
              ),
            ),
        ]);
      },
    );
  }
}

// ───────────── My Shows ─────────────
class MyShowsPage extends StatefulWidget {
  const MyShowsPage({super.key});
  @override
  State<MyShowsPage> createState() => _MyShowsPageState();
}

class _MyShowsPageState extends State<MyShowsPage> {
  String showFilter = 'watching';
  String movieFilter = 'watchlist';

  Widget chips(List<List<String>> opts, String cur, void Function(String) on) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Wrap(spacing: 8, children: [
          for (final o in opts)
            ChoiceChip(
              label: Text(o[1]),
              selected: cur == o[0],
              selectedColor: context.acc,
              labelStyle: TextStyle(color: cur == o[0] ? context.onAcc : null),
              onSelected: (_) => setState(() => on(o[0])),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 4,
        child: Column(children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Align(alignment: Alignment.centerLeft,
                child: Text('My Shows', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900))),
          ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: context.acc,
            indicatorColor: context.acc,
            unselectedLabelColor: context.sub,
            tabs: const [Tab(text: 'TV Shows'), Tab(text: 'Movies'), Tab(text: 'Collections'), Tab(text: 'Upcoming')],
          ),
          Expanded(
            child: AnimatedBuilder(
              animation: store,
              builder: (c, _) => TabBarView(children: [
                ListView(padding: const EdgeInsets.all(16), children: [
                  chips([['watching', 'Watching'], ['watchlist', 'Watchlist']], showFilter, (v) => showFilter = v),
                  for (final it in store.items(type: 'tv', status: showFilter))
                    showFilter == 'watching'
                        ? WatchNextTile(it)
                        : ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: posterImg(c, it.poster, w: 46, h: 68),
                            title: Text(it.title),
                            subtitle: Text(it.year),
                            trailing: IconButton(
                              icon: Icon(Icons.play_circle_outline, color: c.acc),
                              onPressed: () => store.setStatus(it, 'watching'),
                            ),
                            onTap: () => openItem(c, it),
                          ),
                  if (store.items(type: 'tv', status: showFilter).isEmpty)
                    Padding(
                        padding: const EdgeInsets.only(top: 60),
                        child: Center(child: Text('Nothing here yet. Tap + to add shows.', style: TextStyle(color: c.sub)))),
                ]),
                Builder(builder: (c) {
                  final l = store.items(type: 'movie', status: movieFilter);
                  return Column(children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: chips([['watchlist', 'Watchlist'], ['watched', 'Watched']], movieFilter, (v) => movieFilter = v),
                      ),
                    ),
                    Expanded(
                      child: l.isEmpty
                          ? Center(child: Text('No movies here yet.', style: TextStyle(color: c.sub)))
                          : ItemGrid(l),
                    ),
                  ]);
                }),
                Stack(children: [
                  store.cols.isEmpty
                      ? Center(child: Text('Create your first collection.', style: TextStyle(color: c.sub)))
                      : ListView(padding: const EdgeInsets.all(16), children: [
                          for (final n in store.cols.keys)
                            GestureDetector(
                              onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => CollectionPage(n))),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(color: c.crd, borderRadius: BorderRadius.circular(16)),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    Icon(Icons.collections_bookmark, color: c.acc),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(n, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                                    Text('${(store.cols[n] as List).length}', style: TextStyle(color: c.sub)),
                                  ]),
                                  const SizedBox(height: 10),
                                  SizedBox(
                                    height: 80,
                                    child: ListView(scrollDirection: Axis.horizontal, children: [
                                      for (final it in store.colItems(n).take(8))
                                        Padding(padding: const EdgeInsets.only(right: 6),
                                            child: posterImg(c, it.poster, w: 54, h: 80)),
                                    ]),
                                  ),
                                ]),
                              ),
                            ),
                        ]),
                  Positioned(
                    right: 16, bottom: 16,
                    child: FloatingActionButton.extended(
                      backgroundColor: c.acc,
                      foregroundColor: c.onAcc,
                      onPressed: () async {
                        final n = await askName(c, 'New collection');
                        if (n != null && n.isNotEmpty) store.createCol(n);
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('New'),
                    ),
                  ),
                ]),
                ListView(padding: const EdgeInsets.all(16), children: const [UpcomingList()]),
              ]),
            ),
          ),
        ]),
      );
}

class CollectionPage extends StatelessWidget {
  final String name;
  const CollectionPage(this.name, {super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (c, _) {
          if (!store.cols.containsKey(name)) return const Scaffold(body: SizedBox());
          final l = store.colItems(name);
          return Scaffold(
            appBar: AppBar(title: Text(name), actions: [
              IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () {
                  store.deleteCol(name);
                  Navigator.pop(c);
                },
              ),
            ]),
            body: l.isEmpty
                ? Center(child: Text('Empty. Add titles from their detail page.', style: TextStyle(color: c.sub)))
                : ItemGrid(l),
          );
        },
      );
}

// ───────────── Discover ─────────────
class DiscoverPage extends StatelessWidget {
  const DiscoverPage({super.key});

  Widget row(BuildContext c, String t, String path, String type) => Column(children: [
        sectionHead(c, t, action: 'See all',
            onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => ListPage(t, Api.list(path, type: type))))),
        PosterRow(Api.list(path, type: type)),
      ]);

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Text('Discover', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => darkIfPremium(const SearchPage()))),
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: context.crd, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Icon(Icons.search, color: context.sub),
                const SizedBox(width: 8),
                Text('Search movies & TV shows', style: TextStyle(color: context.sub)),
              ]),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.25,
            children: [
              for (final g in genres)
                GestureDetector(
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => ListPage(g.name, Api.genre(g)))),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: LinearGradient(
                          colors: [g.color, g.color.withOpacity(0.5)],
                          begin: Alignment.topLeft, end: Alignment.bottomRight),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(g.icon, color: Colors.white, size: 28),
                      const SizedBox(height: 4),
                      Text(g.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ]),
                  ),
                ),
            ],
          ),
        ),
        row(context, 'Popular Shows', '/tv/popular', 'tv'),
        row(context, 'Popular Movies', '/movie/popular', 'movie'),
        row(context, 'Top Rated Movies', '/movie/top_rated', 'movie'),
        row(context, 'Top Rated Shows', '/tv/top_rated', 'tv'),
        row(context, 'Now in Cinemas', '/movie/now_playing', 'movie'),
        row(context, 'Coming Soon', '/movie/upcoming', 'movie'),
        row(context, 'Airing Now', '/tv/on_the_air', 'tv'),
      ]);
}

// ───────────── Search ─────────────
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  Timer? t;
  String q = '';
  int filter = 0;
  Future<List<Item>> f = Api.list('/trending/all/day');

  void onChange(String v) {
    t?.cancel();
    t = Timer(const Duration(milliseconds: 450), () {
      setState(() {
        q = v.trim();
        f = q.isEmpty ? Api.list('/trending/all/day') : Api.search(q);
      });
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: TextField(
            autofocus: true,
            onChanged: onChange,
            decoration: InputDecoration(
              hintText: tr('Search movies & TV shows...'),
              border: InputBorder.none,
              hintStyle: TextStyle(color: context.sub),
            ),
          ),
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              for (final e in ['All', 'Movies', 'TV Shows'].asMap().entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: filter == e.key,
                    selectedColor: context.acc,
                    labelStyle: TextStyle(color: filter == e.key ? context.onAcc : null),
                    onSelected: (_) => setState(() => filter = e.key),
                  ),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(q.isEmpty ? 'Trending today' : 'Results for "$q"',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Item>>(
              future: f,
              builder: (c, s) {
                if (s.hasError) return errBox(c, s.error);
                if (!s.hasData) return const Center(child: CircularProgressIndicator());
                final l = s.data!.where((e) => filter == 0 || (filter == 1 ? e.isMovie : !e.isMovie)).toList();
                if (l.isEmpty) return Center(child: Text('No results', style: TextStyle(color: c.sub)));
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: l.length,
                  itemBuilder: (c, i) => ResultCard(l[i]),
                );
              },
            ),
          ),
        ]),
      );
}

class ResultCard extends StatelessWidget {
  final Item it;
  const ResultCard(this.it, {super.key});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => openItem(context, it),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: context.crd, borderRadius: BorderRadius.circular(16)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            posterImg(context, it.poster, w: 92, h: 138),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(it.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: context.acc, borderRadius: BorderRadius.circular(6)),
                    child: Text(it.isMovie ? 'MOVIE' : 'SHOW',
                        style: TextStyle(color: context.onAcc, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 8),
                  Text('${it.year}  ★ ${it.rating.toStringAsFixed(1)}',
                      style: TextStyle(color: context.sub, fontSize: 12)),
                ]),
                if (it.genresText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(it.genresText, style: TextStyle(color: context.acc, fontSize: 12)),
                  ),
                const SizedBox(height: 4),
                Text(it.overview.isEmpty ? 'No description.' : it.overview,
                    maxLines: 3, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.sub, fontSize: 12)),
                AnimatedBuilder(
                  animation: store,
                  builder: (c, _) {
                    final st = store.status(it);
                    return Wrap(spacing: 6, children: [
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        avatar: Icon(st == 'watchlist' ? Icons.bookmark : Icons.bookmark_add_outlined, size: 16),
                        label: Text(st == 'watchlist' ? 'In watchlist' : 'Watchlist'),
                        onPressed: () => store.setStatus(it, st == 'watchlist' ? null : 'watchlist'),
                      ),
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        avatar: Icon(Icons.check_circle_outline, size: 16, color: (st == 'watched' || st == 'watching') ? c.acc : null),
                        label: Text(it.isMovie ? (st == 'watched' ? 'Watched' : 'Mark watched') : (st == 'watching' ? 'Following' : 'Follow')),
                        onPressed: () {
                          final target = it.isMovie ? 'watched' : 'watching';
                          store.setStatus(it, st == target ? null : target);
                        },
                      ),
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.play_arrow, size: 16),
                        label: const Text('Trailer'),
                        onPressed: () => playTrailer(context, it),
                      ),
                    ]);
                  },
                ),
              ]),
            ),
          ]),
        ),
      );
}

// ───────────── Details ─────────────
class DetailsPage extends StatelessWidget {
  final Item it;
  const DetailsPage({super.key, required this.it});

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          leading: const Padding(
            padding: EdgeInsets.all(6),
            child: CircleAvatar(backgroundColor: Colors.black54, child: BackButton(color: Colors.white)),
          ),
        ),
        body: FutureBuilder<Map<String, dynamic>>(
          future: Api.detail(it),
          builder: (c, s) {
            if (s.hasError) return errBox(c, s.error);
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final d = s.data!;
            final gs = ((d['genres'] as List?) ?? []).map((g) => g['name'] as String).toList();
            final cast = (((d['credits']?['cast']) as List?) ?? []).take(12).toList();
            final trailer = Api.trailerKey(d);
            String meta;
            if (it.isMovie) {
              final r = d['runtime'];
              meta = [if (it.year.isNotEmpty) it.year, if (r != null && r != 0) '$r min', '★ ${it.rating.toStringAsFixed(1)}'].join(' · ');
            } else {
              meta = [
                if (it.year.isNotEmpty) it.year,
                '${d['number_of_seasons'] ?? '?'} seasons',
                '${d['number_of_episodes'] ?? '?'} eps',
                '★ ${it.rating.toStringAsFixed(1)}'
              ].join(' · ');
            }
            return AnimatedBuilder(
              animation: store,
              builder: (c, _) {
                final st = store.status(it);
                return ListView(padding: EdgeInsets.zero, children: [
                  SizedBox(
                    height: 310,
                    child: Stack(children: [
                      SizedBox(
                        height: 250, width: double.infinity,
                        child: it.backdrop == null
                            ? Container(color: c.crd)
                            : Image.network(img(it.backdrop, 'w780')!, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(color: c.crd)),
                      ),
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter, end: Alignment.bottomCenter,
                              colors: [Colors.transparent, c.th.scaffoldBackgroundColor],
                              stops: const [0.4, 0.95],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 16, right: 16, bottom: 0,
                        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          posterImg(c, it.poster, w: 100, h: 150),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(it.title, maxLines: 3, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                              const SizedBox(height: 4),
                              Text('${it.isMovie ? 'Movie' : 'TV Show'} · $meta',
                                  style: TextStyle(color: c.sub, fontSize: 12)),
                            ]),
                          ),
                        ]),
                      ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Wrap(spacing: 8, runSpacing: 4, children: [for (final g in gs) Chip(label: Text(g))]),
                      const SizedBox(height: 12),
                      LinksSection(it.key),
                      const SizedBox(height: 12),
                      Row(children: [
                        if (trailer != null)
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => playTrailer(c, it),
                              icon: const Icon(Icons.play_arrow),
                              label: const Text('Trailer'),
                            ),
                          ),
                        if (trailer != null) const SizedBox(width: 8),
                        Expanded(
                          child: it.isMovie
                              ? OutlinedButton.icon(
                                  onPressed: () => store.setStatus(it, st == 'watched' ? null : 'watched'),
                                  icon: Icon(st == 'watched' ? Icons.check_circle : Icons.check_circle_outline),
                                  label: Text(st == 'watched' ? 'Watched' : 'Mark watched'))
                              : OutlinedButton.icon(
                                  onPressed: () => store.setStatus(it, st == 'watching' ? null : 'watching'),
                                  icon: Icon(st == 'watching' ? Icons.check : Icons.add),
                                  label: Text(st == 'watching' ? 'Following' : 'Follow')),
                        ),
                      ]),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => store.setStatus(it, st == 'watchlist' ? null : 'watchlist'),
                            icon: Icon(st == 'watchlist' ? Icons.bookmark : Icons.bookmark_add_outlined),
                            label: Text(st == 'watchlist' ? 'In watchlist' : 'Watchlist'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => addToCollection(c, it),
                            icon: const Icon(Icons.collections_bookmark_outlined),
                            label: const Text('Collection'),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 14),
                      if ((d['tagline'] ?? '') != '')
                        Text('"${d['tagline']}"', style: TextStyle(color: c.acc, fontStyle: FontStyle.italic)),
                      const SizedBox(height: 6),
                      Text((d['overview'] ?? '') == '' ? 'No description.' : d['overview'] as String,
                          style: const TextStyle(height: 1.45)),
                      if (!it.isMovie && d['next_episode_to_air'] != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: c.crd, borderRadius: BorderRadius.circular(14)),
                          child: Row(children: [
                            Icon(Icons.event, color: c.acc),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                  'Next episode: S${d['next_episode_to_air']['season_number']}E${d['next_episode_to_air']['episode_number']} · ${fmtDate((d['next_episode_to_air']['air_date'] ?? '') as String)}',
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            Text(untilText((d['next_episode_to_air']['air_date'] ?? '') as String),
                                style: TextStyle(color: c.acc, fontWeight: FontWeight.w800)),
                          ]),
                        ),
                      ],
                      if (cast.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        const Text('Cast', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 130,
                          child: ListView(scrollDirection: Axis.horizontal, children: [
                            for (final p in cast)
                              Container(
                                width: 80,
                                margin: const EdgeInsets.only(right: 10),
                                child: Column(children: [
                                  posterImg(c, p['profile_path'] as String?, w: 80, h: 90, size: 'w185'),
                                  const SizedBox(height: 4),
                                  Text((p['name'] ?? '') as String, maxLines: 2, textAlign: TextAlign.center,
                                      overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                                ]),
                              ),
                          ]),
                        ),
                      ],
                      if (!it.isMovie) ...[
                        const SizedBox(height: 18),
                        const Text('Episodes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      ],
                    ]),
                  ),
                  if (!it.isMovie) EpisodesSection(it: it),
                  const SizedBox(height: 30),
                ]);
              },
            );
          },
        ),
      );
}

class EpisodesSection extends StatelessWidget {
  final Item it;
  const EpisodesSection({super.key, required this.it});
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Ep>>(
        future: Api.episodes(it.id),
        builder: (c, es) {
          if (es.hasError) return Padding(padding: const EdgeInsets.all(16), child: Text('Failed to load episodes', style: TextStyle(color: c.sub)));
          if (!es.hasData) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
          final by = <int, List<Ep>>{};
          for (final e in es.data!) {
            by.putIfAbsent(e.season, () => []).add(e);
          }
          final w = store.watchedEps(it);
          final today = ymd(DateTime.now());
          return Column(children: [
            for (final en in by.entries)
              ExpansionTile(
                title: Text('Season ${en.key}'),
                subtitle: Text('${en.value.where((e) => w.contains(e.id)).length}/${en.value.length} watched',
                    style: TextStyle(color: c.sub, fontSize: 12)),
                children: [
                  ListTile(
                    leading: Icon(Icons.done_all, color: c.acc),
                    title: const Text('Mark season as watched'),
                    onTap: () => store.markEps(it, en.value.where((e) => e.airdate.isNotEmpty && e.airdate.compareTo(today) <= 0).map((e) => e.id)),
                  ),
                  for (final e in en.value)
                    CheckboxListTile(
                      activeColor: c.acc,
                      checkColor: c.onAcc,
                      value: w.contains(e.id),
                      title: Text('E${e.number} · ${e.name}'),
                      subtitle: Text(
                          e.airdate.compareTo(today) > 0 && e.airdate.isNotEmpty
                              ? '${fmtDate(e.airdate)} · ${untilText(e.airdate)}'
                              : fmtDate(e.airdate),
                          style: TextStyle(color: c.sub, fontSize: 12)),
                      onChanged: (_) => store.toggleEp(it, e.id),
                    ),
                ],
              ),
          ]);
        },
      );
}

// ───────────── Profile & Settings ─────────────
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});
  Widget stat(BuildContext c, String n, String l) => Expanded(
        child: Container(
          margin: const EdgeInsets.all(4),
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(color: c.crd, borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            Text(n, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: c.acc)),
            const SizedBox(height: 2),
            Text(l, style: TextStyle(fontSize: 12, color: c.sub)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (c, _) {
          final eps = store.episodesWatched, mv = store.moviesWatched;
          final xp = eps * 10 + mv * 25;
          final mins = eps * 42 + mv * 110;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              const Expanded(child: Text('Profile', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900))),
              IconButton(
                icon: const Icon(Icons.settings),
                onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const SettingsPage())),
              ),
            ]),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: c.crd, borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                CircleAvatar(radius: 32, backgroundColor: c.acc, child: Icon(Icons.person, size: 36, color: c.onAcc)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    GestureDetector(
                      onTap: () async {
                        final n = await askName(c, 'Your name', store.name);
                        if (n != null && n.isNotEmpty) store.setName(n);
                      },
                      child: Text(store.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    ),
                    Text('Level ${xp ~/ 500 + 1} · $xp XP', style: TextStyle(color: c.sub)),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                        value: (xp % 500) / 500, color: c.acc, backgroundColor: c.sub.withOpacity(0.2)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            Row(children: [
              stat(c, '${store.showsCount}', 'Shows'),
              stat(c, '$eps', 'Episodes'),
              stat(c, '$mv', 'Movies'),
            ]),
            Row(children: [
              stat(c, '${(mins / 60).round()} h', 'Watch time (est.)'),
              stat(c, '${store.cols.length}', 'Collections'),
            ]),
          ]);
        },
      );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: AnimatedBuilder(
          animation: Listenable.merge([tctl, store]),
          builder: (c, _) {
            final dark = c.th.brightness == Brightness.dark;
            return ListView(padding: const EdgeInsets.all(16), children: [
              const Text('Language', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ListenableBuilder(
                listenable: L.i,
                builder: (c, _) => L.i.busy
                    ? const LinearProgressIndicator()
                    : DropdownButton<String>(
                        isExpanded: true,
                        value: L.i.code,
                        items: [for (final l in languages) DropdownMenuItem(value: l[0], child: Text(l[1]))],
                        onChanged: (v) async {
                          final messenger = ScaffoldMessenger.of(context);
                          final ok = await L.i.set(v!);
                          Api.reset();
                          if (!ok) messenger.showSnackBar(const SnackBar(content: Text('Translation failed. Check your internet.')));
                        },
                      ),
              ),
              const SizedBox(height: 20),
              const Text('Skin', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              GridView.count(
                crossAxisCount: 3, shrinkWrap: true, childAspectRatio: 1.5,
                mainAxisSpacing: 8, crossAxisSpacing: 8,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (var n = 0; n < skins.length; n++)
                    GestureDetector(
                      onTap: () => tctl.setSkin(n),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            gradient: skinGrad(n),
                            borderRadius: BorderRadius.circular(skins[n].radius),
                            border: Border.all(color: tctl.skin == n ? context.sub : Colors.transparent, width: 4)),
                        child: Text(skins[n].name, textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w800, fontSize: 12)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              const Text('Appearance', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final e in ['System', 'Dark', 'Light'].asMap().entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: tctl.mode == e.key,
                    selectedColor: c.acc,
                    labelStyle: TextStyle(color: tctl.mode == e.key ? c.onAcc : null),
                    onSelected: (_) => tctl.set(m: e.key),
                  ),
              ]),
              const SizedBox(height: 20),
              const Text('Design', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 2.4,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                children: [
                  for (final e in designs.asMap().entries)
                    GestureDetector(
                      onTap: () => tctl.set(d: e.key),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: dark ? e.value.darkCard : e.value.lightCard,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: tctl.design == e.key ? e.value.accent : c.sub.withOpacity(0.2),
                              width: tctl.design == e.key ? 2.5 : 1),
                        ),
                        child: Row(children: [
                          CircleAvatar(radius: 14, backgroundColor: e.value.accent),
                          const SizedBox(width: 8),
                          Expanded(child: Text(e.value.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                          if (tctl.design == e.key) Icon(Icons.check_circle, color: e.value.accent),
                        ]),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              const Text('Notifications', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: c.acc,
                title: const Text('New episode reminders'),
                subtitle: Text('For shows in Watching and Watchlist', style: TextStyle(color: c.sub, fontSize: 12)),
                value: store.notifOn,
                onChanged: (v) async {
                  if (v) {
                    final ok = await Notifs.askPermission();
                    if (!ok && c.mounted) {
                      ScaffoldMessenger.of(c).showSnackBar(const SnackBar(
                          content: Text('Notification permission is off. Enable it in phone settings.')));
                    }
                  }
                  store.setNotif(on: v);
                },
              ),
              if (store.notifOn) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.schedule),
                  title: const Text('Reminder time'),
                  subtitle: Text('${store.notifHour.toString().padLeft(2, '0')}:00'),
                  onTap: () async {
                    final t = await showTimePicker(
                        context: c, initialTime: TimeOfDay(hour: store.notifHour, minute: 0));
                    if (t != null) store.setNotif(hour: t.hour);
                  },
                ),
                Wrap(spacing: 8, children: [
                  for (final e in ['Same day', 'Day before', 'Both'].asMap().entries)
                    ChoiceChip(
                      label: Text(e.value),
                      selected: store.notifBefore == e.key,
                      selectedColor: c.acc,
                      labelStyle: TextStyle(color: store.notifBefore == e.key ? c.onAcc : null),
                      onSelected: (_) => store.setNotif(before: e.key),
                    ),
                ]),
                const SizedBox(height: 6),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.notifications_active, color: c.acc),
                  title: const Text('Send test notification'),
                  onTap: () => Notifs.test(),
                ),
                Text(
                    'Reminders are scheduled on your phone and refreshed each time you open the app. For best results, turn off battery optimization for CineVault.',
                    style: TextStyle(color: c.sub, fontSize: 12)),
              ],
              const SizedBox(height: 24),
              const Text('Data source', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.key),
                title: const Text('TMDB API key'),
                subtitle: Text(Api.key.isEmpty ? 'Not set' : '••••${Api.key.substring(Api.key.length > 4 ? Api.key.length - 4 : 0)}'),
                onTap: () async {
                  final n = await askName(c, 'TMDB API key', Api.key);
                  if (n != null && n.isNotEmpty) store.setKey(n);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.delete_forever, color: Colors.redAccent),
                title: const Text('Clear my library & collections'),
                onTap: () => showDialog(
                  context: c,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Clear all data?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                      TextButton(
                          onPressed: () {
                            store.clearAll();
                            Navigator.pop(ctx);
                          },
                          child: const Text('Clear')),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text('This product uses the TMDB API but is not endorsed or certified by TMDB.',
                  style: TextStyle(color: c.sub, fontSize: 11)),
            ]);
          },
        ),
      );
}
