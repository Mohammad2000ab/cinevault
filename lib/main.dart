import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' hide Person;
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';

import 'cloud.dart';
import 'i18n.dart';
import 'premium.dart';

// ───────────── Theme / Designs ─────────────
class Design {
  final String name; // fallback (English) name
  final String key; // i18n key for the localized name
  final Color accent, darkBg, darkCard, lightBg, lightCard;
  final Color? accent2; // second gold tone -> glossy gradient (Premium skin)
  final double radius; // corner radius used by buttons / chips / tiles
  const Design(
    this.name,
    this.key,
    this.accent,
    this.darkBg,
    this.darkCard,
    this.lightBg,
    this.lightCard, {
    this.accent2,
    this.radius = 14,
  });
  bool get premium => accent2 != null;
  LinearGradient get gradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent2 ?? accent, accent],
  );
}

const designs = <Design>[
  Design(
    'Gold',
    'd_gold',
    Color(0xFFFFC107),
    Color(0xFF0A0A0A),
    Color(0xFF1A1A1A),
    Color(0xFFF7F6F0),
    Colors.white,
  ),
  Design(
    'Royal Purple',
    'd_purple',
    Color(0xFF8B5CF6),
    Color(0xFF0B0A1A),
    Color(0xFF15142B),
    Color(0xFFF5F3FF),
    Colors.white,
  ),
  Design(
    'Crimson',
    'd_crimson',
    Color(0xFFE53935),
    Color(0xFF0D0808),
    Color(0xFF1E1212),
    Color(0xFFFFF5F5),
    Colors.white,
  ),
  Design(
    'Ocean',
    'd_ocean',
    Color(0xFF1E88E5),
    Color(0xFF08111A),
    Color(0xFF101E2C),
    Color(0xFFF1F7FD),
    Colors.white,
  ),
  Design(
    'Emerald',
    'd_emerald',
    Color(0xFF10B981),
    Color(0xFF07110D),
    Color(0xFF0F201A),
    Color(0xFFF0FBF6),
    Colors.white,
  ),
  Design(
    'Amoled Cyan',
    'd_cyan',
    Color(0xFF00E5FF),
    Color(0xFF000000),
    Color(0xFF121212),
    Color(0xFFF2FCFE),
    Colors.white,
  ),
  // NEW: glossy gold + pearl-white / deep-black skin (like the CineVault mockup)
  Design(
    'CineVault Premium',
    'd_premium',
    Color(0xFFE9A92B),
    Color(0xFF07070A),
    Color(0xFF15151B),
    Color(0xFFF2F2F6),
    Colors.white,
    accent2: Color(0xFFFFD98A),
    radius: 26,
  ),
];

ThemeData buildTheme(Design d, bool dark) {
  final base = dark
      ? ThemeData.dark(useMaterial3: true)
      : ThemeData.light(useMaterial3: true);
  final onAcc =
      ThemeData.estimateBrightnessForColor(d.accent) == Brightness.light
      ? Colors.black
      : Colors.white;
  final bg = dark ? d.darkBg : d.lightBg;
  final r = BorderRadius.circular(d.radius);
  return base.copyWith(
    scaffoldBackgroundColor: bg,
    cardColor: dark ? d.darkCard : d.lightCard,
    colorScheme: base.colorScheme.copyWith(
      primary: d.accent,
      onPrimary: onAcc,
      secondary: d.accent,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      elevation: 0,
      foregroundColor: dark ? Colors.white : Colors.black,
    ),
    // Premium skin: pill buttons + pill chips with a gold look
    filledButtonTheme: d.premium
        ? FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: d.accent,
              foregroundColor: Colors.black,
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              textStyle: const TextStyle(fontWeight: FontWeight.w800),
            ),
          )
        : null,
    chipTheme: d.premium
        ? base.chipTheme.copyWith(
            shape: const StadiumBorder(),
            side: BorderSide(color: dark ? Colors.white12 : Colors.black12),
            backgroundColor: dark ? d.darkCard : d.lightCard,
          )
        : null,
    bottomSheetTheme: d.premium
        ? BottomSheetThemeData(
            backgroundColor: dark ? d.darkCard : d.lightCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: r.topLeft),
            ),
          )
        : null,
  );
}

class ThemeCtl extends ChangeNotifier {
  int mode = 1; // 0 system, 1 dark, 2 light
  int design = 0;
  String lang = 'en';
  void set({int? m, int? d}) {
    if (m != null) mode = m;
    if (d != null) design = d;
    store.p.setInt('mode', mode);
    store.p.setInt('design', design);
    notifyListeners();
  }

  void setLang(String code) {
    lang = code;
    curLang = code;
    Api.language = tmdbOf(code);
    Api.reset();
    store.p.setString('lang', code);
    notifyListeners();
    Notifs.requestRefresh();
  }
}

final tctl = ThemeCtl();

extension Ctx on BuildContext {
  ThemeData get th => Theme.of(this);
  Color get acc => th.colorScheme.primary;
  Color get onAcc => th.colorScheme.onPrimary;
  Color get crd => th.cardColor;
  Color get sub =>
      th.brightness == Brightness.dark ? Colors.white60 : Colors.black54;
  bool get isDark => th.brightness == Brightness.dark;
  // true when the "CineVault Premium" skin is active (Theme.of registers the dependency)
  bool get prem {
    Theme.of(this);
    return designs[tctl.design].premium;
  }
}

// ───────────── Models ─────────────
const genreNames = <int, String>{
  28: 'Action',
  12: 'Adventure',
  16: 'Animation',
  35: 'Comedy',
  80: 'Crime',
  99: 'Documentary',
  18: 'Drama',
  10751: 'Family',
  14: 'Fantasy',
  36: 'History',
  27: 'Horror',
  10402: 'Music',
  9648: 'Mystery',
  10749: 'Romance',
  878: 'Sci-Fi',
  53: 'Thriller',
  10752: 'War',
  37: 'Western',
  10759: 'Action & Adventure',
  10765: 'Sci-Fi & Fantasy',
  10762: 'Kids',
  10763: 'News',
  10764: 'Reality',
  10766: 'Soap',
  10767: 'Talk',
  10768: 'War & Politics',
};

class Item {
  final int id;
  final String type, title, overview, date;
  final String? poster, backdrop;
  final double rating;
  final List<int> genreIds;
  Item(
    this.id,
    this.type,
    this.title,
    this.poster,
    this.backdrop,
    this.overview,
    this.date,
    this.rating,
    this.genreIds,
  );
  String get key => '${type == 'movie' ? 'm' : 't'}$id';
  bool get isMovie => type == 'movie';
  String get year => date.length >= 4 ? date.substring(0, 4) : '';
  String get genresText => genreIds
      .map((g) => genreNames[g])
      .whereType<String>()
      .take(3)
      .join(' · ');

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

  factory Item.fromMap(Map m) => Item(
    m['id'] as int,
    m['type'] as String,
    m['title'] as String,
    m['poster'] as String?,
    m['backdrop'] as String?,
    (m['overview'] ?? '') as String,
    (m['date'] ?? '') as String,
    ((m['rating'] ?? 0) as num).toDouble(),
    <int>[],
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'type': type,
    'title': title,
    'poster': poster,
    'backdrop': backdrop,
    'overview': overview,
    'date': date,
    'rating': rating,
  };
}

class Ep {
  final int id, season, number;
  final String name, airdate, overview;
  final String? still;
  Ep(
    this.id,
    this.season,
    this.number,
    this.name,
    this.airdate,
    this.overview,
    this.still,
  );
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
  final String name, key;
  final int movie, tv;
  final IconData icon;
  final Color color;
  const Genre(this.name, this.key, this.movie, this.tv, this.icon, this.color);
}

const genres = <Genre>[
  Genre('Action', 'g_action', 28, 10759, Icons.flash_on, Color(0xFFE65100)),
  Genre('Drama', 'g_drama', 18, 18, Icons.theater_comedy, Color(0xFF6A1B9A)),
  Genre('Comedy', 'g_comedy', 35, 35, Icons.emoji_emotions, Color(0xFFF9A825)),
  Genre(
    'Sci-Fi',
    'g_scifi',
    878,
    10765,
    Icons.rocket_launch,
    Color(0xFF1565C0),
  ),
  Genre(
    'Thriller',
    'g_thriller',
    53,
    9648,
    Icons.psychology,
    Color(0xFF455A64),
  ),
  Genre(
    'Fantasy',
    'g_fantasy',
    14,
    10765,
    Icons.auto_awesome,
    Color(0xFF00897B),
  ),
  Genre(
    'Horror',
    'g_horror',
    27,
    9648,
    Icons.nightlight_round,
    Color(0xFFB71C1C),
  ),
  Genre(
    'Animation',
    'g_animation',
    16,
    16,
    Icons.child_care,
    Color(0xFFD81B60),
  ),
  Genre('Romance', 'g_romance', 10749, 18, Icons.favorite, Color(0xFFC2185B)),
];

// ───────────── Helpers ─────────────
String ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String fmtDate(String a) {
  if (a.isEmpty) return tx('tba');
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
  if (n == 0) return tx('today');
  if (n == 1) return tx('tomorrow');
  if (n < 0) return tx('aired');
  return tx('in_days', {'n': n});
}

String? img(String? p, [String size = 'w342']) =>
    p == null ? null : 'https://image.tmdb.org/t/p/$size$p';

// ───────────── API (TMDB) ─────────────
class Api {
  static String key = const String.fromEnvironment('TMDB_KEY');
  static String language = 'en-US';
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
    final params = <String, String>{
      'api_key': key,
      'language': language,
      ...?q,
    };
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

  static Future<List<Item>> list(
    String path, {
    String? type,
    Map<String, String>? q,
  }) {
    final k = '$language$path${q ?? ''}$type';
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
    final c = _gc['$language${g.name}'];
    if (c != null) return c;
    final f = () async {
      try {
        final a = await list(
          '/discover/movie',
          type: 'movie',
          q: {'with_genres': '${g.movie}', 'sort_by': 'popularity.desc'},
        );
        final b = await list(
          '/discover/tv',
          type: 'tv',
          q: {'with_genres': '${g.tv}', 'sort_by': 'popularity.desc'},
        );
        final out = <Item>[];
        for (int i = 0; i < (a.length > b.length ? a.length : b.length); i++) {
          if (i < a.length) out.add(a[i]);
          if (i < b.length) out.add(b[i]);
        }
        return out;
      } catch (e) {
        _gc.remove('$language${g.name}');
        rethrow;
      }
    }();
    _gc['$language${g.name}'] = f;
    return f;
  }

  static Future<List<Item>> search(String q) =>
      list('/search/multi', q: {'query': q, 'include_adult': 'false'});

  static Future<Map<String, dynamic>> detail(Item i) async =>
      Map<String, dynamic>.from(
        await get('/${i.type}/${i.id}', {
          'append_to_response': 'videos,credits',
          'include_video_language': 'en,null',
        }),
      );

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
        final seasons = (d['seasons'] as List)
            .where((s) => ((s['season_number'] ?? 0) as int) > 0)
            .toList();
        final res = await Future.wait(
          seasons
              .map((s) => get('/tv/$tvId/season/${s['season_number']}'))
              .toList(),
        );
        final out = <Ep>[];
        for (final r in res) {
          for (final e in (r['episodes'] as List)) {
            out.add(Ep.fromJson(e));
          }
        }
        out.sort(
          (a, b) => a.season != b.season
              ? a.season.compareTo(b.season)
              : a.number.compareTo(b.number),
        );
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
    await Future.wait(
      items.map((it) async {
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
      }).toList(),
    );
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
      await _p.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      ready = true;
    } catch (_) {
      ready = false;
    }
  }

  static Future<bool> askPermission() async {
    try {
      final a = _p
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return (await a?.requestNotificationsPermission()) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> test() async {
    if (!ready) return;
    await _p.show(999999, 'CineVault', tx('notif_test_body'), _details);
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
          .where(
            (i) =>
                store.status(i) == 'watching' || store.status(i) == 'watchlist',
          )
          .toList();
      final now = DateTime.now();
      final today = ymd(now);
      final offsets = store.notifBefore == 0
          ? [0]
          : (store.notifBefore == 1 ? [1] : [1, 0]);
      final plans = <Plan>[];
      for (final it in shows) {
        try {
          final eps = await Api.episodes(it.id);
          final fut = eps
              .where(
                (e) => e.airdate.isNotEmpty && e.airdate.compareTo(today) >= 0,
              )
              .take(4);
          for (final e in fut) {
            final d = DateTime.tryParse(e.airdate);
            if (d == null) continue;
            for (final off in offsets) {
              final when = DateTime(
                d.year,
                d.month,
                d.day - off,
                store.notifHour,
                0,
              );
              if (!when.isAfter(now)) continue;
              final code = 'S${e.season}E${e.number}';
              plans.add(
                Plan(
                  when,
                  tx(off == 0 ? 'notif_today' : 'notif_tomorrow', {
                    't': it.title,
                  }),
                  '$code · ${e.name}',
                  (e.id * 2 + (off == 0 ? 0 : 1)) % 2147483647,
                ),
              );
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
  Uint8List? avatar;
  bool notifOn = false;
  int notifHour = 9;
  int notifBefore = 0; // 0 same day, 1 day before, 2 both

  Map<String, dynamic> _dec(String? s) => s == null
      ? <String, dynamic>{}
      : Map<String, dynamic>.from(jsonDecode(s));

  Future<void> load() async {
    p = await SharedPreferences.getInstance();
    lib = _dec(p.getString('lib'));
    cols = _dec(p.getString('cols'));
    name = p.getString('name') ?? 'Mohammad';
    final av = p.getString('avatar');
    if (av != null) avatar = base64Decode(av);
    tctl.mode = p.getInt('mode') ?? 1;
    tctl.design = p.getInt('design') ?? 0;
    final dev = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    tctl.lang = p.getString('lang') ?? (hasLang(dev) ? dev : 'en');
    curLang = tctl.lang;
    Api.language = tmdbOf(tctl.lang);
    notifOn = p.getBool('nOn') ?? false;
    notifHour = p.getInt('nHour') ?? 9;
    notifBefore = p.getInt('nBefore') ?? 0;
    final k = p.getString('tmdb');
    if (Api.key.isEmpty && k != null) Api.key = k;
    Cloud.load(p);
  }

  void _save() {
    p.setString('lib', jsonEncode(lib));
    p.setString('cols', jsonEncode(cols));
    notifyListeners();
    Notifs.requestRefresh();
    Cloud.requestSync(() => [showsCount, episodesWatched, moviesWatched]);
  }

  void setAvatar(Uint8List b) {
    avatar = b;
    p.setString('avatar', base64Encode(b));
    notifyListeners();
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
      lib[it.key] = {
        'item': it.toMap(),
        'status': 'watching',
        'watched': <int>[],
      };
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
      .where(
        (v) =>
            (type == null || v['item']['type'] == type) &&
            (status == null || v['status'] == status),
      )
      .map((v) => Item.fromMap(v['item']))
      .toList()
      .reversed
      .toList();

  int get episodesWatched =>
      lib.values.fold(0, (a, v) => a + ((v['watched'] as List?)?.length ?? 0));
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

  List<Item> colItems(String n) =>
      (cols[n] as List).map((m) => Item.fromMap(m)).toList();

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
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: tctl,
    builder: (c, _) => MaterialApp(
      title: 'CineVault',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(designs[tctl.design], false),
      darkTheme: buildTheme(designs[tctl.design], true),
      themeMode: const [
        ThemeMode.system,
        ThemeMode.dark,
        ThemeMode.light,
      ][tctl.mode],
      locale: Locale(tctl.lang),
      supportedLocales: [for (final l in langs) Locale(l.code)],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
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
Widget posterImg(
  BuildContext c,
  String? path, {
  double? w,
  double? h,
  String size = 'w342',
  double r = 10,
}) {
  final u = img(path, size);
  Widget ph() => Container(
    width: w,
    height: h,
    color: c.crd,
    alignment: Alignment.center,
    child: Icon(Icons.movie_outlined, color: c.sub),
  );
  return ClipRRect(
    borderRadius: BorderRadius.circular(r),
    child: u == null
        ? ph()
        : Image.network(
            u,
            width: w,
            height: h,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => ph(),
            loadingBuilder: (_, child, p) => p == null ? child : ph(),
          ),
  );
}

class Avatar extends StatelessWidget {
  final double r;
  final Uint8List? bytes;
  final String? url;
  const Avatar({super.key, required this.r, this.bytes, this.url});
  @override
  Widget build(BuildContext context) {
    ImageProvider? ip;
    if (bytes != null) {
      ip = MemoryImage(bytes!);
    } else if (url != null) {
      ip = NetworkImage(url!);
    }
    return CircleAvatar(
      radius: r,
      backgroundColor: context.acc,
      backgroundImage: ip,
      child: ip == null
          ? Icon(Icons.person, size: r, color: context.onAcc)
          : null,
    );
  }
}

void openItem(BuildContext c, Item it) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => DetailsPage(it: it)));

Widget errBox(BuildContext c, Object? e) => Center(
  child: Padding(
    padding: const EdgeInsets.all(24),
    child: Text(
      '${c.tr('load_fail')}\n\n${e.toString().replaceFirst('Exception: ', '')}',
      textAlign: TextAlign.center,
      style: TextStyle(color: c.sub),
    ),
  ),
);

Widget sectionHead(
  BuildContext c,
  String t, {
  String? action,
  VoidCallback? onTap,
  IconData? icon,
}) {
  if (c.prem) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, color: kGold2, size: 26),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              t,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
            ),
          ),
          if (action != null)
            GestureDetector(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    action,
                    style: TextStyle(color: c.sub, fontWeight: FontWeight.w600),
                  ),
                  Icon(Icons.chevron_right, size: 20, color: c.sub),
                ],
              ),
            ),
        ],
      ),
    );
  }
  return Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
    child: Row(
      children: [
        Text(
          t,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const Spacer(),
        if (action != null)
          GestureDetector(
            onTap: onTap,
            child: Text(
              action,
              style: TextStyle(color: c.acc, fontWeight: FontWeight.w600),
            ),
          ),
      ],
    ),
  );
}

class PosterCell extends StatelessWidget {
  final Item it;
  final double w;
  const PosterCell(this.it, {super.key, required this.w});
  @override
  Widget build(BuildContext context) =>
      context.prem ? _premium(context) : _classic(context);

  Widget _premium(BuildContext context) {
    final h = w * 1.48;
    return GestureDetector(
      onTap: () => openItem(context, it),
      child: Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: kGold2.withOpacity(0.4)),
          boxShadow: [
            BoxShadow(
              color: kGold2.withOpacity(context.isDark ? 0.18 : 0.22),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(21),
          child: Stack(
            fit: StackFit.expand,
            children: [
              posterImg(context, it.poster, w: w, h: h, r: 0),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.center,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black87],
                  ),
                ),
              ),
              const Positioned(
                top: 8,
                right: 6,
                child: Icon(Icons.more_vert, size: 16, color: Colors.white70),
              ),
              Positioned(
                left: 6,
                right: 6,
                bottom: 10,
                child: Text(
                  it.title,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _classic(BuildContext context) => GestureDetector(
    onTap: () => openItem(context, it),
    child: SizedBox(
      width: w,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              posterImg(context, it.poster, w: w, h: w * 1.5),
              Positioned(
                top: 6,
                left: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    context.tr(it.isMovie ? 'movie' : 'tv_show').toUpperCase(),
                    style: TextStyle(
                      color: context.acc,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              if (it.rating > 0)
                Positioned(
                  bottom: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '★ ${it.rating.toStringAsFixed(1)}',
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            it.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}

class PosterRow extends StatelessWidget {
  final Future<List<Item>> f;
  const PosterRow(this.f, {super.key});
  @override
  Widget build(BuildContext context) {
    final cw =
        (MediaQuery.of(context).size.width - 32 - 24) /
        3; // 3 cards across (premium)
    return SizedBox(
      height: context.prem ? cw * 1.48 + 16 : 108 * 1.5 + 30,
      child: FutureBuilder<List<Item>>(
        future: f,
        builder: (c, s) {
          if (s.hasError) return errBox(c, s.error);
          if (!s.hasData)
            return const Center(child: CircularProgressIndicator());
          return ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: s.data!.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) =>
                PosterCell(s.data![i], w: context.prem ? cw : 108),
          );
        },
      ),
    );
  }
}

class ItemGrid extends StatelessWidget {
  final List<Item> items;
  const ItemGrid(this.items, {super.key});
  @override
  Widget build(BuildContext context) => GridView.builder(
    padding: const EdgeInsets.all(16),
    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 3,
      childAspectRatio: context.prem ? 0.64 : 0.55,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
    ),
    itemCount: items.length,
    itemBuilder: (c, i) =>
        LayoutBuilder(builder: (c, k) => PosterCell(items[i], w: k.maxWidth)),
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
      m.showSnackBar(SnackBar(content: Text(tx('no_trailer'))));
      return;
    }
    await launchUrl(
      Uri.parse('https://www.youtube.com/watch?v=$k'),
      mode: LaunchMode.externalApplication,
    );
  } catch (e) {
    m.showSnackBar(SnackBar(content: Text(tx('trailer_fail'))));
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
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(ctx.tr('cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
          child: Text(ctx.tr('ok')),
        ),
      ],
    ),
  );
}

Future<void> pickAvatar(BuildContext c) async {
  final m = ScaffoldMessenger.of(c);
  try {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );
    if (x == null) return;
    final b = await x.readAsBytes();
    store.setAvatar(b);
    if (Cloud.signedIn) {
      final ok = await Cloud.uploadAvatar(b);
      if (!ok) m.showSnackBar(SnackBar(content: Text(tx('photo_fail'))));
    }
  } catch (_) {
    m.showSnackBar(SnackBar(content: Text(tx('photo_fail'))));
  }
}

void addToCollection(BuildContext context, Item it) {
  showModalBottomSheet(
    context: context,
    backgroundColor: context.crd,
    builder: (_) => AnimatedBuilder(
      animation: store,
      builder: (c, _) => ListView(
        children: [
          ListTile(
            leading: Icon(Icons.add_circle, color: c.acc),
            title: Text(c.tr('new_col')),
            onTap: () async {
              final n = await askName(c, c.tr('col_name'));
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
        ],
      ),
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
    appBar: AppBar(
      actions: [
        IconButton(
          icon: const Icon(Icons.language),
          onPressed: () => pickLanguage(context),
        ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Icon(Icons.movie_filter, size: 64, color: context.acc),
          const SizedBox(height: 12),
          Text(
            context.tr('welcome'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 20),
          Text(
            context.tr('setup_text'),
            style: TextStyle(color: context.sub, height: 1.6),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: ctl,
            decoration: InputDecoration(
              hintText: context.tr('api_key'),
              filled: true,
              fillColor: context.crd,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: () {
                if (ctl.text.trim().isNotEmpty) store.setKey(ctl.text);
              },
              child: Text(context.tr('continue')),
            ),
          ),
        ],
      ),
    ),
  );
}

void pickLanguage(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.crd,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (c, sc) => ListView(
        controller: sc,
        children: [
          for (final l in langs)
            ListTile(
              title: Text(l.name),
              subtitle: l.ui
                  ? null
                  : Text(
                      c.tr('content_only'),
                      style: TextStyle(color: c.sub, fontSize: 12),
                    ),
              trailing: tctl.lang == l.code
                  ? Icon(Icons.check_circle, color: c.acc)
                  : null,
              onTap: () {
                tctl.setLang(l.code);
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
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
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(ic, color: i == idx ? context.acc : context.sub),
          Text(
            l,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: i == idx ? context.acc : context.sub,
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) =>
      context.prem ? _premium(context) : _classic(context);

  List<Widget> _pages() => [
    HomePage(go: (n) => setState(() => i = n)),
    const MyShowsPage(),
    const DiscoverPage(),
    const ProfilePage(),
  ];

  // Premium skin: floating pill bar + raised round search button (like the mockup)
  Widget _premium(BuildContext context) {
    final d = designs[tctl.design];
    final inset = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: i == 2
          ? d.darkBg
          : null, // the Search tab is always dark in the mockup
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.only(bottom: 92 + inset),
              child: IndexedStack(index: i, children: _pages()),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: PremiumNavBar(
                dark: context.isDark || i == 2,
                index: i,
                items: [
                  PremiumNavItem(Icons.home_rounded, context.tr('home')),
                  PremiumNavItem(
                    Icons.video_library_rounded,
                    context.tr('library'),
                  ),
                  PremiumNavItem(Icons.explore_rounded, context.tr('discover')),
                  PremiumNavItem(Icons.person_rounded, context.tr('profile')),
                ],
                onTap: (k) => setState(() => i = k),
                onSearch: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SearchPage()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _classic(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: IndexedStack(index: i, children: _pages()),
    ),
    bottomNavigationBar: Container(
      decoration: BoxDecoration(
        color: context.crd,
        border: Border(top: BorderSide(color: context.sub.withOpacity(0.2))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              nav(0, Icons.home_rounded, context.tr('home')),
              nav(1, Icons.live_tv, context.tr('my_shows')),
              Expanded(
                child: Center(
                  child: GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SearchPage()),
                    ),
                    child: Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: context.acc,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.add, color: context.onAcc, size: 30),
                    ),
                  ),
                ),
              ),
              nav(2, Icons.explore, context.tr('discover')),
              nav(3, Icons.person, context.tr('profile')),
            ],
          ),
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
      if (c.prem) {
        return ListView(
          padding: const EdgeInsets.only(bottom: 8),
          children: [
            PremiumHeader(go: go),
            const PremiumHero(),
            sectionHead(
              c,
              c.tr('trending_now'),
              icon: Icons.star_rounded,
              action: c.tr('see_all'),
              onTap: () => Navigator.push(
                c,
                MaterialPageRoute(
                  builder: (_) => ListPage(
                    c.tr('trending_now'),
                    Api.list('/trending/all/week'),
                  ),
                ),
              ),
            ),
            PosterRow(Api.list('/trending/all/week')),
            sectionHead(
              c,
              c.tr('continue_watching'),
              icon: Icons.movie_creation_rounded,
              action: c.tr('see_all'),
              onTap: () => go(1),
            ),
            if (watching.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  c.tr('follow_hint'),
                  style: TextStyle(color: c.sub),
                ),
              ),
            for (final it in watching.take(3))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: WatchNextTile(it),
              ),
            sectionHead(c, c.tr('upcoming_eps'), icon: Icons.event_rounded),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: UpcomingList(limit: 4),
            ),
            sectionHead(
              c,
              c.tr('trending_shows'),
              icon: Icons.live_tv_rounded,
              action: c.tr('see_all'),
              onTap: () => Navigator.push(
                c,
                MaterialPageRoute(
                  builder: (_) => ListPage(
                    c.tr('trending_shows'),
                    Api.list('/trending/tv/week', type: 'tv'),
                  ),
                ),
              ),
            ),
            PosterRow(Api.list('/trending/tv/week', type: 'tv')),
            sectionHead(
              c,
              c.tr('trending_movies'),
              icon: Icons.local_movies_rounded,
              action: c.tr('see_all'),
              onTap: () => Navigator.push(
                c,
                MaterialPageRoute(
                  builder: (_) => ListPage(
                    c.tr('trending_movies'),
                    Api.list('/trending/movie/week', type: 'movie'),
                  ),
                ),
              ),
            ),
            PosterRow(Api.list('/trending/movie/week', type: 'movie')),
          ],
        );
      }
      return ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: c.acc,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: c.onAcc,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'CINE',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                ),
                Text(
                  'VAULT',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: c.acc,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () => Navigator.push(
                    c,
                    MaterialPageRoute(builder: (_) => const SearchPage()),
                  ),
                ),
              ],
            ),
          ),
          const HeroCarousel(),
          sectionHead(
            c,
            c.tr('continue_watching'),
            action: c.tr('see_all'),
            onTap: () => go(1),
          ),
          if (watching.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(c.tr('follow_hint'), style: TextStyle(color: c.sub)),
            ),
          for (final it in watching.take(3))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: WatchNextTile(it),
            ),
          sectionHead(c, c.tr('upcoming_eps')),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: UpcomingList(limit: 4),
          ),
          sectionHead(
            c,
            c.tr('trending_shows'),
            action: c.tr('see_all'),
            onTap: () => Navigator.push(
              c,
              MaterialPageRoute(
                builder: (_) => ListPage(
                  c.tr('trending_shows'),
                  Api.list('/trending/tv/week', type: 'tv'),
                ),
              ),
            ),
          ),
          PosterRow(Api.list('/trending/tv/week', type: 'tv')),
          sectionHead(
            c,
            c.tr('trending_movies'),
            action: c.tr('see_all'),
            onTap: () => Navigator.push(
              c,
              MaterialPageRoute(
                builder: (_) => ListPage(
                  c.tr('trending_movies'),
                  Api.list('/trending/movie/week', type: 'movie'),
                ),
              ),
            ),
          ),
          PosterRow(Api.list('/trending/movie/week', type: 'movie')),
        ],
      );
    },
  );
}

class PremiumHeader extends StatelessWidget {
  final void Function(int) go;
  const PremiumHeader({super.key, required this.go});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([store, Cloud.state]),
    builder: (c, _) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Row(
        children: [
          ShaderMask(
            shaderCallback: (r) => goldGrad.createShader(r),
            blendMode: BlendMode.srcIn,
            child: const Icon(
              Icons.play_arrow_rounded,
              size: 62,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Cine',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        height: 1.05,
                      ),
                    ),
                    ShaderMask(
                      shaderCallback: (r) => goldGrad.createShader(r),
                      blendMode: BlendMode.srcIn,
                      child: const Text(
                        'Vault',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          height: 1.05,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  '${c.tr('tab_movies')} • ${c.tr('tab_tv')} • ${c.tr('more')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.notifications_none_rounded, size: 30),
            onPressed: () => Navigator.push(
              c,
              MaterialPageRoute(builder: (_) => const SettingsPage()),
            ),
          ),
          GestureDetector(
            onTap: () => go(3),
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black,
              ),
              child: Avatar(r: 22, bytes: store.avatar, url: Cloud.avatarUrl),
            ),
          ),
        ],
      ),
    ),
  );
}

class PremiumHero extends StatefulWidget {
  const PremiumHero({super.key});
  @override
  State<PremiumHero> createState() => _PremiumHeroState();
}

class _PremiumHeroState extends State<PremiumHero> {
  final pc = PageController();
  int cur = 0;
  late final Future<List<Item>> f = Api.list('/trending/all/week');

  @override
  void dispose() {
    pc.dispose();
    super.dispose();
  }

  Widget _page(BuildContext c, Item it, int n) => GestureDetector(
    onTap: () => openItem(c, it),
    child: ClipPath(
      clipper: const HeroClipper(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.network(
            img(it.backdrop, 'w1280')!,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(color: c.crd),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black26, Colors.transparent, Colors.black87],
                stops: [0.0, 0.35, 0.85],
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 76,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    gradient: goldGrad,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: Colors.black,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        c.tr('popular'),
                        style: const TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  it.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 31,
                    fontWeight: FontWeight.w800,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        [
                          if (it.genresText.isNotEmpty) it.genresText,
                          if (it.year.isNotEmpty) it.year,
                        ].join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => pc.animateToPage(
                        cur + 1 < n ? cur + 1 : 0,
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOut,
                      ),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.black45,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white24),
                        ),
                        child: const Icon(
                          Icons.chevron_right,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                GestureDetector(
                  onTap: () => playTrailer(c, it),
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.black,
                          size: 26,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          c.tr('watch_trailer'),
                          style: const TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    for (var k = 0; k < n; k++)
                      Container(
                        width: k == cur ? 22 : 8,
                        height: 8,
                        margin: const EdgeInsetsDirectional.only(end: 6),
                        decoration: BoxDecoration(
                          color: k == cur ? Colors.white : Colors.white38,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: SizedBox(
      height: 450,
      child: FutureBuilder<List<Item>>(
        future: f,
        builder: (c, s) {
          if (s.hasError) return errBox(c, s.error);
          if (!s.hasData)
            return const Center(child: CircularProgressIndicator());
          final l = s.data!.where((e) => e.backdrop != null).take(5).toList();
          if (l.isEmpty) return const SizedBox();
          return Stack(
            children: [
              PageView.builder(
                controller: pc,
                itemCount: l.length,
                onPageChanged: (v) => setState(() => cur = v),
                itemBuilder: (c, i) => _page(c, l[i], l.length),
              ),
              const IgnorePointer(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: GoldWavePainter(),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class HeroCarousel extends StatefulWidget {
  const HeroCarousel({super.key});
  @override
  State<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<HeroCarousel> {
  final pc = PageController(viewportFraction: 0.92);
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 220,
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
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        img(it.backdrop, 'w780')!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(color: c.crd),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Colors.black87],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 12,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              it.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              '${c.tr(it.isMovie ? 'movie' : 'tv_show')} · ${it.year} · ★ ${it.rating.toStringAsFixed(1)}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 8),
                            FilledButton.icon(
                              onPressed: () => playTrailer(c, it),
                              icon: const Icon(Icons.play_arrow),
                              label: Text(c.tr('watch_trailer')),
                            ),
                          ],
                        ),
                      ),
                    ],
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
        final aired = eps
            .where(
              (e) => e.airdate.isNotEmpty && e.airdate.compareTo(today) <= 0,
            )
            .toList();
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
        if (c.prem) {
          final prog = aired.isEmpty ? 0.0 : done / aired.length;
          final String line;
          if (s.hasError) {
            line = c.tr('net_error');
          } else if (!s.hasData) {
            line = c.tr('loading');
          } else if (n != null) {
            line = 'S${two(n.season)} • E${two(n.number)}';
          } else {
            line = c.tr('up_to_date');
          }
          final thumb = img(it.backdrop ?? it.poster, 'w342');
          return GestureDetector(
            onTap: () => openItem(context, it),
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.crd,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(c.isDark ? 0.4 : 0.08),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      width: 150,
                      height: 98,
                      child: thumb == null
                          ? Container(color: c.th.scaffoldBackgroundColor)
                          : Image.network(
                              thumb,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                color: c.th.scaffoldBackgroundColor,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          it.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          line,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  minHeight: 5,
                                  value: prog,
                                  color: kGold2,
                                  backgroundColor: c.sub.withOpacity(0.2),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${(prog * 100).round()}%',
                              style: TextStyle(fontSize: 11, color: c.sub),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => openItem(context, it),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: const BoxDecoration(
                        color: Color(0xFF111116),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return GestureDetector(
          onTap: () => openItem(context, it),
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: c.crd,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                posterImg(c, it.poster, w: 64, h: 96),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        it.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      if (s.hasError)
                        Text(
                          c.tr('net_error'),
                          style: const TextStyle(color: Colors.redAccent),
                        )
                      else if (!s.hasData)
                        Text(c.tr('loading'), style: TextStyle(color: c.sub))
                      else if (n != null) ...[
                        Text(
                          'S${two(n.season)} | E${two(n.number)}',
                          style: TextStyle(
                            color: c.acc,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          n.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.sub),
                        ),
                      ] else ...[
                        Text(
                          c.tr('up_to_date'),
                          style: const TextStyle(color: Colors.greenAccent),
                        ),
                        if (fut != null)
                          Text(
                            c.tr('next_n', {
                              'c': 'S${two(fut.season)}E${two(fut.number)}',
                              'w': untilText(fut.airdate),
                            }),
                            style: TextStyle(color: c.sub, fontSize: 12),
                          ),
                      ],
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: aired.isEmpty ? 0 : done / aired.length,
                        color: c.acc,
                        backgroundColor: c.sub.withOpacity(0.2),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        c.tr('eps_progress', {'d': done, 'n': aired.length}),
                        style: TextStyle(fontSize: 11, color: c.sub),
                      ),
                    ],
                  ),
                ),
                if (n != null)
                  IconButton(
                    iconSize: 38,
                    color: c.acc,
                    icon: const Icon(Icons.check_circle_outline),
                    onPressed: () => store.toggleEp(it, n!.id),
                  ),
              ],
            ),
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
      return Text(
        context.tr('follow_see_air'),
        style: TextStyle(color: context.sub),
      );
    }
    return FutureBuilder<List<Up>>(
      future: Api.upcoming(items),
      builder: (c, s) {
        if (!s.hasData)
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        var l = s.data!;
        if (l.isEmpty)
          return Text(c.tr('no_upcoming'), style: TextStyle(color: c.sub));
        if (limit != null) l = l.take(limit!).toList();
        return Column(
          children: [
            for (final u in l)
              GestureDetector(
                onTap: () => openItem(c, u.it),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: c.crd,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      posterImg(c, u.it.poster, w: 46, h: 68),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              u.it.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'S${u.ep.season} E${u.ep.number} · ${u.ep.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.sub, fontSize: 12),
                            ),
                            Text(
                              fmtDate(u.ep.airdate),
                              style: TextStyle(color: c.sub, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        untilText(u.ep.airdate),
                        style: TextStyle(
                          color: c.acc,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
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

  Widget chips(List<String> opts, String cur, void Function(String) on) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Wrap(
          spacing: 8,
          children: [
            for (final o in opts)
              ChoiceChip(
                label: Text(context.tr(o)),
                selected: cur == o,
                selectedColor: context.acc,
                labelStyle: TextStyle(color: cur == o ? context.onAcc : null),
                onSelected: (_) => setState(() => on(o)),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    child: Column(
      children: [
        if (context.prem) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                const Icon(Icons.bar_chart_rounded, color: kGold2, size: 32),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.tr('my_library'),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.search_rounded, size: 28),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SearchPage()),
                  ),
                ),
              ],
            ),
          ),
          Builder(
            builder: (c) {
              final tc = DefaultTabController.of(c);
              return AnimatedBuilder(
                animation: tc,
                builder: (_, __) => PillTabs(
                  labels: [
                    c.tr('tab_tv'),
                    c.tr('tab_movies'),
                    c.tr('tab_cols'),
                    c.tr('tab_upcoming'),
                  ],
                  index: tc.index,
                  onSelect: (k) => tc.animateTo(k),
                ),
              );
            },
          ),
          const SizedBox(height: 4),
        ] else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                context.tr('my_shows'),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: context.acc,
            indicatorColor: context.acc,
            unselectedLabelColor: context.sub,
            tabs: [
              Tab(text: context.tr('tab_tv')),
              Tab(text: context.tr('tab_movies')),
              Tab(text: context.tr('tab_cols')),
              Tab(text: context.tr('tab_upcoming')),
            ],
          ),
        ],
        Expanded(
          child: AnimatedBuilder(
            animation: store,
            builder: (c, _) => TabBarView(
              children: [
                ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    chips(
                      ['watching', 'watchlist'],
                      showFilter,
                      (v) => showFilter = v,
                    ),
                    for (final it in store.items(
                      type: 'tv',
                      status: showFilter,
                    ))
                      showFilter == 'watching'
                          ? WatchNextTile(it)
                          : ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: posterImg(c, it.poster, w: 46, h: 68),
                              title: Text(it.title),
                              subtitle: Text(it.year),
                              trailing: IconButton(
                                icon: Icon(
                                  Icons.play_circle_outline,
                                  color: c.acc,
                                ),
                                onPressed: () =>
                                    store.setStatus(it, 'watching'),
                              ),
                              onTap: () => openItem(c, it),
                            ),
                    if (store.items(type: 'tv', status: showFilter).isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 60),
                        child: Center(
                          child: Text(
                            c.tr('nothing_here'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: c.sub),
                          ),
                        ),
                      ),
                  ],
                ),
                Builder(
                  builder: (c) {
                    final l = store.items(type: 'movie', status: movieFilter);
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: chips(
                              ['watchlist', 'watched'],
                              movieFilter,
                              (v) => movieFilter = v,
                            ),
                          ),
                        ),
                        Expanded(
                          child: l.isEmpty
                              ? Center(
                                  child: Text(
                                    c.tr('no_movies'),
                                    style: TextStyle(color: c.sub),
                                  ),
                                )
                              : ItemGrid(l),
                        ),
                      ],
                    );
                  },
                ),
                Stack(
                  children: [
                    store.cols.isEmpty
                        ? Center(
                            child: Text(
                              c.tr('create_first_col'),
                              style: TextStyle(color: c.sub),
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              for (final n in store.cols.keys)
                                GestureDetector(
                                  onTap: () => Navigator.push(
                                    c,
                                    MaterialPageRoute(
                                      builder: (_) => CollectionPage(n),
                                    ),
                                  ),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: c.crd,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.collections_bookmark,
                                              color: c.acc,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                n,
                                                style: const TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              '${(store.cols[n] as List).length}',
                                              style: TextStyle(color: c.sub),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        SizedBox(
                                          height: 80,
                                          child: ListView(
                                            scrollDirection: Axis.horizontal,
                                            children: [
                                              for (final it
                                                  in store.colItems(n).take(8))
                                                Padding(
                                                  padding:
                                                      const EdgeInsetsDirectional.only(
                                                        end: 6,
                                                      ),
                                                  child: posterImg(
                                                    c,
                                                    it.poster,
                                                    w: 54,
                                                    h: 80,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                    PositionedDirectional(
                      end: 16,
                      bottom: 16,
                      child: FloatingActionButton.extended(
                        backgroundColor: c.acc,
                        foregroundColor: c.onAcc,
                        onPressed: () async {
                          final n = await askName(c, c.tr('new_col'));
                          if (n != null && n.isNotEmpty) store.createCol(n);
                        },
                        icon: const Icon(Icons.add),
                        label: Text(c.tr('new')),
                      ),
                    ),
                  ],
                ),
                ListView(
                  padding: const EdgeInsets.all(16),
                  children: const [UpcomingList()],
                ),
              ],
            ),
          ),
        ),
        if (context.prem)
          Builder(
            builder: (c) {
              final tc = DefaultTabController.of(c);
              return AnimatedBuilder(
                animation: store,
                builder: (c, _) => GestureDetector(
                  onTap: () {
                    setState(() => movieFilter = 'watchlist');
                    tc.animateTo(1);
                  },
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.crd,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: kGold2.withOpacity(0.25)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(
                            c.isDark ? 0.4 : 0.08,
                          ),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            gradient: goldGrad,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.movie_creation_rounded,
                            color: Colors.black,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.tr('your_watchlist'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                c.tr('items_n', {
                                  'n': store.items(status: 'watchlist').length,
                                }),
                                style: TextStyle(color: c.sub, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, color: c.sub),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    ),
  );
}

class CollectionPage extends StatelessWidget {
  final String name;
  const CollectionPage(this.name, {super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (c, _) {
      if (!store.cols.containsKey(name))
        return const Scaffold(body: SizedBox());
      final l = store.colItems(name);
      return Scaffold(
        appBar: AppBar(
          title: Text(name),
          actions: [
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () {
                store.deleteCol(name);
                Navigator.pop(c);
              },
            ),
          ],
        ),
        body: l.isEmpty
            ? Center(
                child: Text(c.tr('empty_col'), style: TextStyle(color: c.sub)),
              )
            : ItemGrid(l),
      );
    },
  );
}

// ───────────── Discover ─────────────
const _genreEmoji = <String, String>{
  'g_action': '⚔️',
  'g_drama': '🎭',
  'g_comedy': '😊',
  'g_scifi': '🪐',
  'g_thriller': '🕵️',
  'g_fantasy': '🧙',
  'g_horror': '👻',
  'g_animation': '🧸',
  'g_romance': '❤️',
};

class DiscoverPage extends StatelessWidget {
  const DiscoverPage({super.key});

  Widget row(BuildContext c, String tk, String path, String type) => Column(
    children: [
      sectionHead(
        c,
        c.tr(tk),
        action: c.tr('see_all'),
        onTap: () => Navigator.push(
          c,
          MaterialPageRoute(
            builder: (_) => ListPage(c.tr(tk), Api.list(path, type: type)),
          ),
        ),
      ),
      PosterRow(Api.list(path, type: type)),
    ],
  );

  @override
  Widget build(BuildContext context) =>
      context.prem ? _premium(context) : _classic(context);

  // Premium skin: always dark, like the Search screen in the mockup
  Widget _premium(BuildContext context) => Theme(
    data: buildTheme(designs[tctl.design], true),
    child: Builder(
      builder: (c) {
        void openSearch() => Navigator.push(
          c,
          MaterialPageRoute(builder: (_) => const SearchPage()),
        );
        return Container(
          color: c.th.scaffoldBackgroundColor,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: openSearch,
                        child: Container(
                          height: 52,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: c.crd,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.search_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  c.tr('search_movies_tv'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: c.sub),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: openSearch,
                      child: const SizedBox(
                        width: 48,
                        height: 52,
                        child: Icon(
                          Icons.tune_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              sectionHead(
                c,
                '${c.tr('popular_searches')} 🔥',
                action: c.tr('see_all'),
                onTap: () => Navigator.push(
                  c,
                  MaterialPageRoute(
                    builder: (_) => ListPage(
                      c.tr('popular_searches'),
                      Api.list('/trending/all/day'),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 112,
                child: FutureBuilder<List<Item>>(
                  future: Api.list('/trending/all/day'),
                  builder: (c, s) {
                    if (s.hasError) return errBox(c, s.error);
                    if (!s.hasData)
                      return const Center(child: CircularProgressIndicator());
                    final l = s.data!.take(12).toList();
                    return ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: l.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 14),
                      itemBuilder: (c, i) => GestureDetector(
                        onTap: () => openItem(c, l[i]),
                        child: SizedBox(
                          width: 76,
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(1.5),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(24),
                                  gradient: const LinearGradient(
                                    colors: [kGold1, kGold3],
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(22),
                                  child: SizedBox(
                                    width: 70,
                                    height: 70,
                                    child: img(l[i].poster, 'w185') == null
                                        ? Container(color: c.crd)
                                        : Image.network(
                                            img(l[i].poster, 'w185')!,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                Container(color: c.crd),
                                          ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                l[i].title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              sectionHead(c, c.tr('genres')),
              SizedBox(
                height: 96,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: genres.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (c, i) {
                    final g = genres[i];
                    return GestureDetector(
                      onTap: () => Navigator.push(
                        c,
                        MaterialPageRoute(
                          builder: (_) => ListPage(c.tr(g.key), Api.genre(g)),
                        ),
                      ),
                      child: Container(
                        width: 84,
                        decoration: BoxDecoration(
                          color: c.crd,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: Colors.white24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.4),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _genreEmoji[g.key] ?? '🎬',
                              style: const TextStyle(fontSize: 32),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              c.tr(g.key),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              row(c, 'popular_shows', '/tv/popular', 'tv'),
              row(c, 'popular_movies', '/movie/popular', 'movie'),
              row(c, 'top_movies', '/movie/top_rated', 'movie'),
              row(c, 'top_shows', '/tv/top_rated', 'tv'),
              row(c, 'in_cinemas', '/movie/now_playing', 'movie'),
              row(c, 'coming_soon', '/movie/upcoming', 'movie'),
              row(c, 'airing_now', '/tv/on_the_air', 'tv'),
            ],
          ),
        );
      },
    ),
  );

  Widget _classic(BuildContext context) => ListView(
    padding: const EdgeInsets.only(bottom: 24),
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Text(
          context.tr('discover'),
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SearchPage()),
          ),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: context.crd,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(Icons.search, color: context.sub),
                const SizedBox(width: 8),
                Text(
                  context.tr('search_movies_tv'),
                  style: TextStyle(color: context.sub),
                ),
              ],
            ),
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
                  context,
                  MaterialPageRoute(
                    builder: (_) => ListPage(context.tr(g.key), Api.genre(g)),
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: LinearGradient(
                      colors: [g.color, g.color.withOpacity(0.5)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(g.icon, color: Colors.white, size: 28),
                      const SizedBox(height: 4),
                      Text(
                        context.tr(g.key),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      row(context, 'popular_shows', '/tv/popular', 'tv'),
      row(context, 'popular_movies', '/movie/popular', 'movie'),
      row(context, 'top_movies', '/movie/top_rated', 'movie'),
      row(context, 'top_shows', '/tv/top_rated', 'tv'),
      row(context, 'in_cinemas', '/movie/now_playing', 'movie'),
      row(context, 'coming_soon', '/movie/upcoming', 'movie'),
      row(context, 'airing_now', '/tv/on_the_air', 'tv'),
    ],
  );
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
  Widget build(BuildContext context) {
    if (!context.prem) return _scaffold(context);
    // Premium skin: Search is always dark, like the mockup
    return Theme(
      data: buildTheme(designs[tctl.design], true),
      child: Builder(builder: _scaffold),
    );
  }

  Widget _scaffold(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: TextField(
        autofocus: true,
        onChanged: onChange,
        decoration: InputDecoration(
          hintText: context.tr('search_ph'),
          border: context.prem
              ? OutlineInputBorder(
                  borderRadius: BorderRadius.circular(26),
                  borderSide: BorderSide.none,
                )
              : InputBorder.none,
          filled: context.prem,
          fillColor: context.crd,
          prefixIcon: context.prem ? const Icon(Icons.search_rounded) : null,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          hintStyle: TextStyle(color: context.sub),
        ),
      ),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final e in ['all', 'tab_movies', 'tab_tv'].asMap().entries)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text(context.tr(e.value)),
                    selected: filter == e.key,
                    selectedColor: context.acc,
                    labelStyle: TextStyle(
                      color: filter == e.key ? context.onAcc : null,
                    ),
                    onSelected: (_) => setState(() => filter = e.key),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              q.isEmpty
                  ? context.tr('trending_today')
                  : context.tr('results_for', {'q': q}),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Item>>(
            future: f,
            builder: (c, s) {
              if (s.hasError) return errBox(c, s.error);
              if (!s.hasData)
                return const Center(child: CircularProgressIndicator());
              final l = s.data!
                  .where(
                    (e) =>
                        filter == 0 || (filter == 1 ? e.isMovie : !e.isMovie),
                  )
                  .toList();
              if (l.isEmpty)
                return Center(
                  child: Text(
                    c.tr('no_results'),
                    style: TextStyle(color: c.sub),
                  ),
                );
              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: l.length,
                itemBuilder: (c, i) => ResultCard(l[i]),
              );
            },
          ),
        ),
      ],
    ),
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
      decoration: BoxDecoration(
        color: context.crd,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          posterImg(context, it.poster, w: 92, h: 138),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  it.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: context.acc,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        context
                            .tr(it.isMovie ? 'movie' : 'tv_show')
                            .toUpperCase(),
                        style: TextStyle(
                          color: context.onAcc,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${it.year}  ★ ${it.rating.toStringAsFixed(1)}',
                      style: TextStyle(color: context.sub, fontSize: 12),
                    ),
                  ],
                ),
                if (it.genresText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      it.genresText,
                      style: TextStyle(color: context.acc, fontSize: 12),
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  it.overview.isEmpty ? context.tr('no_desc') : it.overview,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: context.sub, fontSize: 12),
                ),
                AnimatedBuilder(
                  animation: store,
                  builder: (c, _) {
                    final st = store.status(it);
                    return Wrap(
                      spacing: 6,
                      children: [
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(
                            st == 'watchlist'
                                ? Icons.bookmark
                                : Icons.bookmark_add_outlined,
                            size: 16,
                          ),
                          label: Text(
                            c.tr(
                              st == 'watchlist' ? 'in_watchlist' : 'watchlist',
                            ),
                          ),
                          onPressed: () => store.setStatus(
                            it,
                            st == 'watchlist' ? null : 'watchlist',
                          ),
                        ),
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(
                            Icons.check_circle_outline,
                            size: 16,
                            color: (st == 'watched' || st == 'watching')
                                ? c.acc
                                : null,
                          ),
                          label: Text(
                            c.tr(
                              it.isMovie
                                  ? (st == 'watched'
                                        ? 'watched'
                                        : 'mark_watched')
                                  : (st == 'watching' ? 'following' : 'follow'),
                            ),
                          ),
                          onPressed: () {
                            final target = it.isMovie ? 'watched' : 'watching';
                            store.setStatus(it, st == target ? null : target);
                          },
                        ),
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.play_arrow, size: 16),
                          label: Text(c.tr('trailer')),
                          onPressed: () => playTrailer(context, it),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

// ───────────── Details ─────────────
class DetailsPage extends StatelessWidget {
  final Item it;
  const DetailsPage({super.key, required this.it});

  @override
  Widget build(BuildContext context) {
    if (!context.prem) return _scaffold(context);
    // Premium skin: details are always dark, like the mockup
    return Theme(
      data: buildTheme(designs[tctl.design], true),
      child: Builder(builder: _scaffold),
    );
  }

  Widget _scaffold(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      leading: context.prem
          ? const BackButton(color: Colors.white)
          : const Padding(
              padding: EdgeInsets.all(6),
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: BackButton(color: Colors.white),
              ),
            ),
      actions: [
        if (context.prem)
          AnimatedBuilder(
            animation: store,
            builder: (c, _) => IconButton(
              icon: Icon(
                store.status(it) == 'watchlist'
                    ? Icons.bookmark
                    : Icons.bookmark_border_rounded,
                color: kGold2,
                size: 30,
              ),
              onPressed: () => store.setStatus(
                it,
                store.status(it) == 'watchlist' ? null : 'watchlist',
              ),
            ),
          ),
      ],
    ),
    body: FutureBuilder<Map<String, dynamic>>(
      future: Api.detail(it),
      builder: (c, s) {
        if (s.hasError) return errBox(c, s.error);
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final d = s.data!;
        final gs = ((d['genres'] as List?) ?? [])
            .map((g) => g['name'] as String)
            .toList();
        final cast = (((d['credits']?['cast']) as List?) ?? [])
            .take(12)
            .toList();
        final trailer = Api.trailerKey(d);
        String meta;
        if (it.isMovie) {
          final r = d['runtime'];
          meta = [
            if (it.year.isNotEmpty) it.year,
            if (r != null && r != 0) c.tr('min_n', {'n': r}),
            '★ ${it.rating.toStringAsFixed(1)}',
          ].join(' · ');
        } else {
          meta = [
            if (it.year.isNotEmpty) it.year,
            c.tr('seasons_n', {'n': d['number_of_seasons'] ?? '?'}),
            c.tr('eps_n', {'n': d['number_of_episodes'] ?? '?'}),
            '★ ${it.rating.toStringAsFixed(1)}',
          ].join(' · ');
        }
        final overview = (d['overview'] ?? '') as String;
        final nextEp = d['next_episode_to_air'];
        return AnimatedBuilder(
          animation: store,
          builder: (c, _) {
            final st = store.status(it);
            if (c.prem)
              return _premium(c, d, gs, cast, trailer, overview, nextEp, st);
            return ListView(
              padding: EdgeInsets.zero,
              children: [
                SizedBox(
                  height: 310,
                  child: Stack(
                    children: [
                      SizedBox(
                        height: 250,
                        width: double.infinity,
                        child: it.backdrop == null
                            ? Container(color: c.crd)
                            : Image.network(
                                img(it.backdrop, 'w780')!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    Container(color: c.crd),
                              ),
                      ),
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                c.th.scaffoldBackgroundColor,
                              ],
                              stops: const [0.4, 0.95],
                            ),
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        start: 16,
                        end: 16,
                        bottom: 0,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            posterImg(c, it.poster, w: 100, h: 150),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    it.title,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${c.tr(it.isMovie ? 'movie' : 'tv_show')} · $meta',
                                    style: TextStyle(
                                      color: c.sub,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [for (final g in gs) Chip(label: Text(g))],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          if (trailer != null)
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => playTrailer(c, it),
                                icon: const Icon(Icons.play_arrow),
                                label: Text(c.tr('trailer')),
                              ),
                            ),
                          if (trailer != null) const SizedBox(width: 8),
                          Expanded(
                            child: it.isMovie
                                ? OutlinedButton.icon(
                                    onPressed: () => store.setStatus(
                                      it,
                                      st == 'watched' ? null : 'watched',
                                    ),
                                    icon: Icon(
                                      st == 'watched'
                                          ? Icons.check_circle
                                          : Icons.check_circle_outline,
                                    ),
                                    label: Text(
                                      c.tr(
                                        st == 'watched'
                                            ? 'watched'
                                            : 'mark_watched',
                                      ),
                                    ),
                                  )
                                : OutlinedButton.icon(
                                    onPressed: () => store.setStatus(
                                      it,
                                      st == 'watching' ? null : 'watching',
                                    ),
                                    icon: Icon(
                                      st == 'watching'
                                          ? Icons.check
                                          : Icons.add,
                                    ),
                                    label: Text(
                                      c.tr(
                                        st == 'watching'
                                            ? 'following'
                                            : 'follow',
                                      ),
                                    ),
                                  ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => store.setStatus(
                                it,
                                st == 'watchlist' ? null : 'watchlist',
                              ),
                              icon: Icon(
                                st == 'watchlist'
                                    ? Icons.bookmark
                                    : Icons.bookmark_add_outlined,
                              ),
                              label: Text(
                                c.tr(
                                  st == 'watchlist'
                                      ? 'in_watchlist'
                                      : 'watchlist',
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => addToCollection(c, it),
                              icon: const Icon(
                                Icons.collections_bookmark_outlined,
                              ),
                              label: Text(c.tr('collection')),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if ((d['tagline'] ?? '') != '')
                        Text(
                          '"${d['tagline']}"',
                          style: TextStyle(
                            color: c.acc,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        overview.isEmpty ? c.tr('no_desc') : overview,
                        style: const TextStyle(height: 1.45),
                      ),
                      if (!it.isMovie && nextEp != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: c.crd,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.event, color: c.acc),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${c.tr('next_episode')}: S${nextEp['season_number']}E${nextEp['episode_number']} · ${fmtDate((nextEp['air_date'] ?? '') as String)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                untilText((nextEp['air_date'] ?? '') as String),
                                style: TextStyle(
                                  color: c.acc,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (cast.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Text(
                          c.tr('cast'),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 130,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              for (final p in cast)
                                Container(
                                  width: 80,
                                  margin: const EdgeInsetsDirectional.only(
                                    end: 10,
                                  ),
                                  child: Column(
                                    children: [
                                      posterImg(
                                        c,
                                        p['profile_path'] as String?,
                                        w: 80,
                                        h: 90,
                                        size: 'w185',
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        (p['name'] ?? '') as String,
                                        maxLines: 2,
                                        textAlign: TextAlign.center,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      if (!it.isMovie) ...[
                        const SizedBox(height: 18),
                        Text(
                          c.tr('episodes'),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!it.isMovie) EpisodesSection(it: it),
                const SizedBox(height: 30),
              ],
            );
          },
        );
      },
    ),
  );

  Widget _premium(
    BuildContext c,
    Map<String, dynamic> d,
    List<String> gs,
    List cast,
    String? trailer,
    String overview,
    dynamic nextEp,
    String? st,
  ) {
    String hm(int m) => '${m ~/ 60}h ${m % 60}m';
    final rt = d['runtime'];
    final meta = [
      if (it.year.isNotEmpty) it.year,
      if (it.isMovie && rt is int && rt > 0) hm(rt),
      if (!it.isMovie) c.tr('seasons_n', {'n': d['number_of_seasons'] ?? '?'}),
    ].join(' • ');
    final bg = c.th.scaffoldBackgroundColor;
    final tagline = (d['tagline'] ?? '') as String;

    Widget backdrop({double? h}) => it.backdrop == null
        ? Container(color: c.crd)
        : Image.network(
            img(it.backdrop, 'w1280')!,
            height: h,
            width: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(color: c.crd),
          );

    final videos = trailer == null
        ? Text(c.tr('no_trailer'), style: TextStyle(color: c.sub))
        : GestureDetector(
            onTap: () => playTrailer(c, it),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                height: 170,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    backdrop(),
                    Container(color: Colors.black38),
                    Center(
                      child: Container(
                        width: 66,
                        height: 66,
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white70, width: 2),
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 42,
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      end: 14,
                      bottom: 10,
                      child: Text(
                        c.tr('trailer'),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );

    final actions = Row(
      children: [
        Expanded(
          child: it.isMovie
              ? GlassPill(
                  label: c.tr(st == 'watched' ? 'watched' : 'mark_watched'),
                  icon: st == 'watched'
                      ? Icons.check_circle
                      : Icons.check_circle_outline,
                  onTap: () =>
                      store.setStatus(it, st == 'watched' ? null : 'watched'),
                )
              : GlassPill(
                  label: c.tr(st == 'watching' ? 'following' : 'follow'),
                  icon: st == 'watching' ? Icons.check : Icons.add,
                  onTap: () =>
                      store.setStatus(it, st == 'watching' ? null : 'watching'),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GlassPill(
            label: c.tr('collection'),
            icon: Icons.collections_bookmark_outlined,
            onTap: () => addToCollection(c, it),
          ),
        ),
      ],
    );

    final detailsPage = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        actions,
        const SizedBox(height: 14),
        if (tagline.isEmpty && (it.isMovie || nextEp == null))
          Text(c.tr('no_desc'), style: TextStyle(color: c.sub)),
        if (tagline.isNotEmpty)
          Text(
            '"$tagline"',
            style: const TextStyle(
              color: kGold2,
              fontStyle: FontStyle.italic,
              fontSize: 16,
            ),
          ),
        if (!it.isMovie && nextEp != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.crd,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              children: [
                const Icon(Icons.event, color: kGold2),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${c.tr('next_episode')}: S${nextEp['season_number']}E${nextEp['episode_number']} · ${fmtDate((nextEp['air_date'] ?? '') as String)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  untilText((nextEp['air_date'] ?? '') as String),
                  style: const TextStyle(
                    color: kGold2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );

    final castPage = cast.isEmpty
        ? Text(c.tr('no_desc'), style: TextStyle(color: c.sub))
        : SizedBox(
            height: 124,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final p in cast)
                  Container(
                    width: 82,
                    margin: const EdgeInsetsDirectional.only(end: 12),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: goldGrad,
                          ),
                          child: posterImg(
                            c,
                            p['profile_path'] as String?,
                            w: 70,
                            h: 70,
                            size: 'w185',
                            r: 35,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          (p['name'] ?? '') as String,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        SizedBox(
          height: 540,
          child: Stack(
            children: [
              Positioned.fill(child: backdrop()),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black45, Colors.transparent, bg],
                      stops: const [0.0, 0.4, 0.97],
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                end: 0,
                top: 118,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: const BoxDecoration(
                    gradient: goldGrad,
                    borderRadius: BorderRadiusDirectional.horizontal(
                      start: Radius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'HD',
                    style: TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                start: 16,
                end: 16,
                bottom: 6,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: kGold2, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: kGold2.withOpacity(0.35),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                      child: posterImg(c, it.poster, w: 108, h: 162, r: 16),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            it.title,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                color: kGold2,
                                size: 22,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${it.rating.toStringAsFixed(1)}/10',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: kGold2,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'TMDB',
                                  style: TextStyle(
                                    color: Colors.black,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(meta, style: TextStyle(color: c.sub)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final g in gs.take(3))
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black26,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: Colors.white38),
                                  ),
                                  child: Text(
                                    g,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                overview.isEmpty ? c.tr('no_desc') : overview,
                style: const TextStyle(height: 1.5, fontSize: 15),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: GoldPill(
                      label: c.tr('play'),
                      icon: Icons.play_arrow_rounded,
                      onTap: () => playTrailer(c, it),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: GlassPill(
                      label: c.tr(
                        st == 'watchlist' ? 'in_watchlist' : 'watchlist',
                      ),
                      icon: st == 'watchlist' ? Icons.bookmark : Icons.add,
                      onTap: () => store.setStatus(
                        it,
                        st == 'watchlist' ? null : 'watchlist',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              PremiumTabs(
                labels: [
                  c.tr('videos'),
                  c.tr('details'),
                  c.tr('cast'),
                  if (!it.isMovie) c.tr('episodes'),
                ],
                pages: [
                  videos,
                  detailsPage,
                  castPage,
                  if (!it.isMovie) EpisodesSection(it: it),
                ],
              ),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ],
    );
  }
}

class EpisodesSection extends StatelessWidget {
  final Item it;
  const EpisodesSection({super.key, required this.it});
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Ep>>(
    future: Api.episodes(it.id),
    builder: (c, es) {
      if (es.hasError)
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Text(c.tr('fail_eps'), style: TextStyle(color: c.sub)),
        );
      if (!es.hasData)
        return const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        );
      final by = <int, List<Ep>>{};
      for (final e in es.data!) {
        by.putIfAbsent(e.season, () => []).add(e);
      }
      final w = store.watchedEps(it);
      final today = ymd(DateTime.now());
      return Column(
        children: [
          for (final en in by.entries)
            ExpansionTile(
              title: Text(c.tr('season_n', {'n': en.key})),
              subtitle: Text(
                c.tr('watched_progress', {
                  'd': en.value.where((e) => w.contains(e.id)).length,
                  'n': en.value.length,
                }),
                style: TextStyle(color: c.sub, fontSize: 12),
              ),
              children: [
                ListTile(
                  leading: Icon(Icons.done_all, color: c.acc),
                  title: Text(c.tr('mark_season')),
                  onTap: () => store.markEps(
                    it,
                    en.value
                        .where(
                          (e) =>
                              e.airdate.isNotEmpty &&
                              e.airdate.compareTo(today) <= 0,
                        )
                        .map((e) => e.id),
                  ),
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
                      style: TextStyle(color: c.sub, fontSize: 12),
                    ),
                    onChanged: (_) => store.toggleEp(it, e.id),
                  ),
              ],
            ),
        ],
      );
    },
  );
}

// ───────────── Profile ─────────────
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Future<List<int>>? cf;

  Widget stat(BuildContext c, String n, String l, {VoidCallback? onTap}) =>
      Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.all(4),
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: c.crd,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Text(
                  n,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: c.acc,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: c.sub),
                ),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([store, Cloud.state]),
    builder: (c, _) {
      final eps = store.episodesWatched, mv = store.moviesWatched;
      final xp = eps * 10 + mv * 25;
      final mins = eps * 42 + mv * 110;
      if (!Cloud.signedIn) {
        cf = null;
      } else {
        cf ??= Cloud.counts(Cloud.uid!);
      }
      if (c.prem) return _premium(c, eps, mv, xp, mins);
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  c.tr('profile'),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.settings),
                onPressed: () => Navigator.push(
                  c,
                  MaterialPageRoute(builder: (_) => const SettingsPage()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.crd,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => pickAvatar(c),
                  child: Stack(
                    children: [
                      Avatar(r: 36, bytes: store.avatar, url: Cloud.avatarUrl),
                      PositionedDirectional(
                        end: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: c.th.scaffoldBackgroundColor,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.camera_alt, size: 16, color: c.acc),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: () async {
                          final n = await askName(
                            c,
                            c.tr('display_name'),
                            store.name,
                          );
                          if (n != null && n.isNotEmpty) store.setName(n);
                        },
                        child: Text(
                          store.name,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (Cloud.signedIn && Cloud.username != null)
                        Text(
                          '@${Cloud.username}',
                          style: TextStyle(color: c.acc),
                        ),
                      Text(
                        c.tr('level_xp', {'l': xp ~/ 500 + 1, 'xp': xp}),
                        style: TextStyle(color: c.sub),
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: (xp % 500) / 500,
                        color: c.acc,
                        backgroundColor: c.sub.withOpacity(0.2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (Cloud.signedIn)
            FutureBuilder<List<int>>(
              future: cf,
              builder: (c, s) {
                final f = s.data;
                return Row(
                  children: [
                    stat(
                      c,
                      f == null ? '…' : '${f[0]}',
                      c.tr('followers'),
                      onTap: () => Navigator.push(
                        c,
                        MaterialPageRoute(
                          builder: (_) => FollowListPage(Cloud.uid!, true),
                        ),
                      ),
                    ),
                    stat(
                      c,
                      f == null ? '…' : '${f[1]}',
                      c.tr('following_n'),
                      onTap: () => Navigator.push(
                        c,
                        MaterialPageRoute(
                          builder: (_) => FollowListPage(Cloud.uid!, false),
                        ),
                      ),
                    ),
                  ],
                );
              },
            )
          else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: c.crd,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(Icons.groups, color: c.acc),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      c.tr('sign_in_needed'),
                      style: TextStyle(color: c.sub),
                    ),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.push(
                      c,
                      MaterialPageRoute(builder: (_) => const AuthPage()),
                    ),
                    child: Text(c.tr('sign_in')),
                  ),
                ],
              ),
            ),
          if (Cloud.signedIn)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  c,
                  MaterialPageRoute(builder: (_) => const PeoplePage()),
                ),
                icon: const Icon(Icons.person_search),
                label: Text(c.tr('find_people')),
              ),
            ),
          Row(
            children: [
              stat(c, '${store.showsCount}', c.tr('shows')),
              stat(c, '$eps', c.tr('episodes')),
              stat(c, '$mv', c.tr('tab_movies')),
            ],
          ),
          Row(
            children: [
              stat(c, '${(mins / 60).round()} h', c.tr('watch_time')),
              stat(c, '${store.cols.length}', c.tr('tab_cols')),
            ],
          ),
        ],
      );
    },
  );

  Widget _premium(BuildContext c, int eps, int mv, int xp, int mins) {
    Widget ps(IconData ic, String v, String l) => Expanded(
      child: Column(
        children: [
          Icon(ic, color: kGold2, size: 30),
          const SizedBox(height: 6),
          Text(
            v,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            l,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white60, fontSize: 11),
          ),
        ],
      ),
    );
    Widget row(IconData ic, String t, VoidCallback on) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: Icon(ic, color: kGold2),
      title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
      trailing: Icon(Icons.chevron_right, color: c.sub),
      onTap: on,
    );
    Widget div() => Divider(height: 1, color: c.sub.withOpacity(0.15));
    Widget vdiv() => Container(width: 1, height: 52, color: Colors.white12);
    final rated = store.items().where((e) => e.rating > 0).toList();
    final avg = rated.isEmpty
        ? 0.0
        : rated.map((e) => e.rating).reduce((a, b) => a + b) / rated.length;
    void openSettings() => Navigator.push(
      c,
      MaterialPageRoute(builder: (_) => const SettingsPage()),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: IconButton(
            icon: const Icon(Icons.settings_outlined, color: kGold2, size: 28),
            onPressed: openSettings,
          ),
        ),
        Center(
          child: GestureDetector(
            onTap: () => pickAvatar(c),
            child: Container(
              padding: const EdgeInsets.all(2.5),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: goldGrad,
              ),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.th.scaffoldBackgroundColor,
                ),
                child: Avatar(r: 50, bytes: store.avatar, url: Cloud.avatarUrl),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: GestureDetector(
            onTap: () async {
              final n = await askName(c, c.tr('display_name'), store.name);
              if (n != null && n.isNotEmpty) store.setName(n);
            },
            child: Text(
              store.name,
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
            ),
          ),
        ),
        if (Cloud.signedIn && Cloud.username != null)
          Center(
            child: Text(
              '@${Cloud.username}',
              style: const TextStyle(
                color: kGold2,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              c.tr('level_xp', {'l': xp ~/ 500 + 1, 'xp': xp}),
              style: TextStyle(color: c.sub),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.workspace_premium_rounded,
              color: kGold2,
              size: 20,
            ),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF22222A), Color(0xFF0B0B0E)],
            ),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: kGold2.withOpacity(0.3)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.25),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              ps(
                Icons.play_arrow_rounded,
                '${(mins / 60).round()}h',
                c.tr('watch_time'),
              ),
              vdiv(),
              ps(Icons.movie_creation_rounded, '$mv', c.tr('tab_movies')),
              vdiv(),
              ps(
                Icons.star_rounded,
                avg == 0 ? '–' : avg.toStringAsFixed(1),
                c.tr('avg_rating'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Cloud.signedIn
              ? GoldPill(
                  label: c.tr('find_people'),
                  icon: Icons.arrow_forward_rounded,
                  trailingIcon: true,
                  onTap: () => Navigator.push(
                    c,
                    MaterialPageRoute(builder: (_) => const PeoplePage()),
                  ),
                )
              : GoldPill(
                  label: c.tr('sign_in'),
                  icon: Icons.arrow_forward_rounded,
                  trailingIcon: true,
                  onTap: () => Navigator.push(
                    c,
                    MaterialPageRoute(builder: (_) => const AuthPage()),
                  ),
                ),
        ),
        if (Cloud.signedIn)
          FutureBuilder<List<int>>(
            future: cf,
            builder: (c, s) {
              final f = s.data;
              return Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  children: [
                    stat(
                      c,
                      f == null ? '…' : '${f[0]}',
                      c.tr('followers'),
                      onTap: () => Navigator.push(
                        c,
                        MaterialPageRoute(
                          builder: (_) => FollowListPage(Cloud.uid!, true),
                        ),
                      ),
                    ),
                    stat(
                      c,
                      f == null ? '…' : '${f[1]}',
                      c.tr('following_n'),
                      onTap: () => Navigator.push(
                        c,
                        MaterialPageRoute(
                          builder: (_) => FollowListPage(Cloud.uid!, false),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        const SizedBox(height: 18),
        Container(
          child: Column(
            children: [
              row(Icons.bookmark_border_rounded, c.tr('watchlist'), () {
                Navigator.push(
                  c,
                  MaterialPageRoute(
                    builder: (_) => ListPage(
                      c.tr('watchlist'),
                      Future.value(store.items(status: 'watchlist')),
                    ),
                  ),
                );
              }),
              div(),
              row(Icons.settings_outlined, c.tr('settings'), openSettings),
            ],
          ),
        ),
      ],
    );
  }
}

// ───────────── Accounts / People ─────────────
class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  bool signup = false, busy = false;
  String? err, info;
  final email = TextEditingController();
  final pass = TextEditingController();
  final user = TextEditingController();
  final url = TextEditingController(text: Cloud.url);
  final key = TextEditingController(text: Cloud.anon);

  InputDecoration deco(String hint, {IconData? icon}) => InputDecoration(
    hintText: hint,
    prefixIcon: icon == null ? null : Icon(icon),
    filled: true,
    fillColor: context.crd,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );

  Future<void> submit() async {
    final ctx = context;
    if (signup && !RegExp(r'^[a-zA-Z0-9_]{3,20}$').hasMatch(user.text.trim())) {
      setState(() => err = ctx.tr('bad_username'));
      return;
    }
    if (pass.text.length < 6) {
      setState(() => err = ctx.tr('bad_password'));
      return;
    }
    setState(() {
      busy = true;
      err = null;
      info = null;
    });
    final r = signup
        ? await Cloud.signUp(email.text.trim(), pass.text, user.text.trim())
        : await Cloud.signIn(email.text.trim(), pass.text);
    if (!mounted) return;
    if (r == null) {
      Cloud.requestSync(
        () => [store.showsCount, store.episodesWatched, store.moviesWatched],
      );
      if (store.avatar != null) Cloud.uploadAvatar(store.avatar!);
      Navigator.pop(context);
      return;
    }
    setState(() {
      busy = false;
      if (r == 'confirm') {
        info = tx('confirm_email');
        signup = false;
      } else if (r == 'username_taken') {
        err = tx('username_taken');
      } else {
        err = r;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr(signup ? 'sign_up' : 'sign_in'))),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (!Cloud.configured) ...[
          Text(
            context.tr('server_missing'),
            style: TextStyle(color: context.sub, height: 1.5),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: url,
            decoration: deco(context.tr('server_url'), icon: Icons.dns),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: key,
            decoration: deco(context.tr('server_key'), icon: Icons.key),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              if (url.text.trim().isNotEmpty && key.text.trim().isNotEmpty) {
                Cloud.setServer(url.text, key.text);
                setState(() {});
              }
            },
            child: Text(context.tr('save')),
          ),
        ] else ...[
          if (signup) ...[
            TextField(
              controller: user,
              decoration: deco(
                context.tr('username'),
                icon: Icons.alternate_email,
              ),
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: deco(context.tr('email'), icon: Icons.email_outlined),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: pass,
            obscureText: true,
            decoration: deco(context.tr('password'), icon: Icons.lock_outline),
          ),
          if (err != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                err!,
                style: const TextStyle(color: Colors.redAccent),
              ),
            ),
          if (info != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(info!, style: TextStyle(color: context.acc)),
            ),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: busy ? null : submit,
              child: busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(context.tr(signup ? 'sign_up' : 'sign_in')),
            ),
          ),
          TextButton(
            onPressed: () => setState(() {
              signup = !signup;
              err = null;
            }),
            child: Text(context.tr(signup ? 'have_account' : 'no_account')),
          ),
        ],
      ],
    ),
  );
}

class PersonTile extends StatelessWidget {
  final Person p;
  const PersonTile(this.p, {super.key});
  @override
  Widget build(BuildContext context) => ListTile(
    leading: Avatar(r: 22, url: p.avatar),
    title: Text(
      '@${p.username}',
      style: const TextStyle(fontWeight: FontWeight.w700),
    ),
    subtitle: Text(
      '${p.shows} ${context.tr('shows')} · ${p.episodes} ${context.tr('episodes')}',
      style: TextStyle(color: context.sub, fontSize: 12),
    ),
    onTap: () =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => UserPage(p))),
  );
}

class PeoplePage extends StatefulWidget {
  const PeoplePage({super.key});
  @override
  State<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends State<PeoplePage> {
  Timer? t;
  String q = '';
  Future<List<Person>> f = Cloud.search('');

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
        onChanged: (v) {
          t?.cancel();
          t = Timer(const Duration(milliseconds: 450), () {
            setState(() {
              q = v.trim();
              f = Cloud.search(q);
            });
          });
        },
        decoration: InputDecoration(
          hintText: context.tr('search_people'),
          border: InputBorder.none,
          hintStyle: TextStyle(color: context.sub),
        ),
      ),
    ),
    body: Column(
      children: [
        if (q.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                context.tr('top_watchers'),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ),
          ),
        Expanded(
          child: FutureBuilder<List<Person>>(
            future: f,
            builder: (c, s) {
              if (!s.hasData)
                return const Center(child: CircularProgressIndicator());
              if (s.data!.isEmpty)
                return Center(
                  child: Text(
                    c.tr('no_results'),
                    style: TextStyle(color: c.sub),
                  ),
                );
              return ListView(
                children: [for (final p in s.data!) PersonTile(p)],
              );
            },
          ),
        ),
      ],
    ),
  );
}

class FollowListPage extends StatelessWidget {
  final String id;
  final bool followers;
  const FollowListPage(this.id, this.followers, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.tr(followers ? 'followers' : 'following_n')),
    ),
    body: FutureBuilder<List<Person>>(
      future: Cloud.followList(id, followers),
      builder: (c, s) {
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        if (s.data!.isEmpty)
          return Center(
            child: Text(c.tr('no_results'), style: TextStyle(color: c.sub)),
          );
        return ListView(children: [for (final p in s.data!) PersonTile(p)]);
      },
    ),
  );
}

class UserPage extends StatefulWidget {
  final Person p;
  const UserPage(this.p, {super.key});
  @override
  State<UserPage> createState() => _UserPageState();
}

class _UserPageState extends State<UserPage> {
  late Future<List<int>> cf = Cloud.counts(widget.p.id);
  bool? isF;
  int bump = 0;

  @override
  void initState() {
    super.initState();
    Cloud.isFollowing(widget.p.id).then((v) {
      if (mounted) setState(() => isF = v);
    });
  }

  Future<void> toggle() async {
    final was = isF == true;
    final ok = was
        ? await Cloud.unfollow(widget.p.id)
        : await Cloud.follow(widget.p.id);
    if (ok && mounted) {
      setState(() {
        isF = !was;
        bump += was ? -1 : 1;
      });
    }
  }

  Widget stat(BuildContext c, String n, String l) => Expanded(
    child: Container(
      margin: const EdgeInsets.all(4),
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: c.crd,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            n,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: c.acc,
            ),
          ),
          Text(l, style: TextStyle(fontSize: 12, color: c.sub)),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    return Scaffold(
      appBar: AppBar(title: Text('@${p.username}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(child: Avatar(r: 48, url: p.avatar)),
          const SizedBox(height: 10),
          Center(
            child: Text(
              '@${p.username}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 14),
          FutureBuilder<List<int>>(
            future: cf,
            builder: (c, s) {
              final f = s.data;
              return Row(
                children: [
                  stat(
                    c,
                    f == null ? '…' : '${f[0] + bump}',
                    c.tr('followers'),
                  ),
                  stat(c, f == null ? '…' : '${f[1]}', c.tr('following_n')),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: isF == null
                ? const Center(child: CircularProgressIndicator())
                : (isF!
                      ? OutlinedButton(
                          onPressed: toggle,
                          child: Text(context.tr('following')),
                        )
                      : FilledButton(
                          onPressed: toggle,
                          child: Text(context.tr('follow')),
                        )),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              stat(context, '${p.shows}', context.tr('shows')),
              stat(context, '${p.episodes}', context.tr('episodes')),
              stat(context, '${p.movies}', context.tr('tab_movies')),
            ],
          ),
        ],
      ),
    );
  }
}

// ───────────── Settings ─────────────
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('settings'))),
    body: AnimatedBuilder(
      animation: Listenable.merge([tctl, store, Cloud.state]),
      builder: (c, _) {
        final dark = c.th.brightness == Brightness.dark;
        final curName = langs
            .firstWhere((l) => l.code == tctl.lang, orElse: () => langs.first)
            .name;
        Widget head(String k) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Text(
            c.tr(k),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            head('language'),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.language, color: c.acc),
              title: Text(curName),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => pickLanguage(c),
            ),
            head('account'),
            if (Cloud.signedIn) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Avatar(
                  r: 18,
                  bytes: store.avatar,
                  url: Cloud.avatarUrl,
                ),
                title: Text(c.tr('signed_in_as', {'u': Cloud.username ?? ''})),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.photo_camera),
                title: Text(c.tr('change_photo')),
                onTap: () => pickAvatar(c),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.logout, color: Colors.redAccent),
                title: Text(c.tr('sign_out')),
                onTap: () => Cloud.signOut(),
              ),
            ] else
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.login, color: c.acc),
                title: Text('${c.tr('sign_in')} / ${c.tr('sign_up')}'),
                onTap: () => Navigator.push(
                  c,
                  MaterialPageRoute(builder: (_) => const AuthPage()),
                ),
              ),
            head('appearance'),
            Wrap(
              spacing: 8,
              children: [
                for (final e in ['system', 'dark', 'light'].asMap().entries)
                  ChoiceChip(
                    label: Text(c.tr(e.value)),
                    selected: tctl.mode == e.key,
                    selectedColor: c.acc,
                    labelStyle: TextStyle(
                      color: tctl.mode == e.key ? c.onAcc : null,
                    ),
                    onSelected: (_) => tctl.set(m: e.key),
                  ),
              ],
            ),
            head('design'),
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
                        gradient: e.value.premium
                            ? LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: dark
                                    ? [
                                        e.value.accent.withOpacity(0.28),
                                        e.value.darkCard,
                                      ]
                                    : [
                                        e.value.accent2!.withOpacity(0.45),
                                        e.value.lightCard,
                                      ],
                              )
                            : null,
                        borderRadius: BorderRadius.circular(
                          e.value.premium ? 22 : 14,
                        ),
                        border: Border.all(
                          color: tctl.design == e.key
                              ? e.value.accent
                              : c.sub.withOpacity(0.2),
                          width: tctl.design == e.key ? 2.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          e.value.premium
                              ? Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: e.value.gradient,
                                  ),
                                  child: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 18,
                                    color: Colors.black,
                                  ),
                                )
                              : CircleAvatar(
                                  radius: 14,
                                  backgroundColor: e.value.accent,
                                ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              c.tr(e.value.key),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (tctl.design == e.key)
                            Icon(Icons.check_circle, color: e.value.accent),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            if (designs[tctl.design].premium)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  c.tr('d_premium_sub'),
                  style: TextStyle(color: c.sub, fontSize: 12),
                ),
              ),
            head('notifications'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: c.acc,
              title: Text(c.tr('ep_reminders')),
              subtitle: Text(
                c.tr('for_shows'),
                style: TextStyle(color: c.sub, fontSize: 12),
              ),
              value: store.notifOn,
              onChanged: (v) async {
                if (v) {
                  final ok = await Notifs.askPermission();
                  if (!ok && c.mounted) {
                    ScaffoldMessenger.of(c).showSnackBar(
                      SnackBar(content: Text(c.tr('notif_denied'))),
                    );
                  }
                }
                store.setNotif(on: v);
              },
            ),
            if (store.notifOn) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule),
                title: Text(c.tr('reminder_time')),
                subtitle: Text(
                  '${store.notifHour.toString().padLeft(2, '0')}:00',
                ),
                onTap: () async {
                  final t = await showTimePicker(
                    context: c,
                    initialTime: TimeOfDay(hour: store.notifHour, minute: 0),
                  );
                  if (t != null) store.setNotif(hour: t.hour);
                },
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final e in [
                    'same_day',
                    'day_before',
                    'both',
                  ].asMap().entries)
                    ChoiceChip(
                      label: Text(c.tr(e.value)),
                      selected: store.notifBefore == e.key,
                      selectedColor: c.acc,
                      labelStyle: TextStyle(
                        color: store.notifBefore == e.key ? c.onAcc : null,
                      ),
                      onSelected: (_) => store.setNotif(before: e.key),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.notifications_active, color: c.acc),
                title: Text(c.tr('test_notif')),
                onTap: () => Notifs.test(),
              ),
              Text(
                c.tr('notif_note'),
                style: TextStyle(color: c.sub, fontSize: 12),
              ),
            ],
            head('data_source'),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.key),
              title: Text(c.tr('api_key')),
              subtitle: Text(
                Api.key.isEmpty
                    ? c.tr('not_set')
                    : '••••${Api.key.substring(Api.key.length > 4 ? Api.key.length - 4 : 0)}',
              ),
              onTap: () async {
                final n = await askName(c, c.tr('api_key'), Api.key);
                if (n != null && n.isNotEmpty) store.setKey(n);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.dns),
              title: Text(c.tr('server_url')),
              subtitle: Text(Cloud.url.isEmpty ? c.tr('not_set') : Cloud.url),
              onTap: () async {
                final u = await askName(c, c.tr('server_url'), Cloud.url);
                if (u == null || u.isEmpty) return;
                if (!c.mounted) return;
                final k = await askName(c, c.tr('server_key'), Cloud.anon);
                if (k != null && k.isNotEmpty) Cloud.setServer(u, k);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.delete_forever,
                color: Colors.redAccent,
              ),
              title: Text(c.tr('clear_data')),
              onTap: () => showDialog(
                context: c,
                builder: (ctx) => AlertDialog(
                  title: Text(ctx.tr('clear_q')),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(ctx.tr('cancel')),
                    ),
                    TextButton(
                      onPressed: () {
                        store.clearAll();
                        Navigator.pop(ctx);
                      },
                      child: Text(ctx.tr('clear')),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'This product uses the TMDB API but is not endorsed or certified by TMDB.',
              style: TextStyle(color: c.sub, fontSize: 11),
            ),
          ],
        );
      },
    ),
  );
}
