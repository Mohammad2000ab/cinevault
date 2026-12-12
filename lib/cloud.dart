import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class Person {
  final String id, username;
  final String? avatar;
  final int shows, episodes, movies;
  Person(this.id, this.username, this.avatar, this.shows, this.episodes, this.movies);
  factory Person.fromJson(Map<String, dynamic> j) => Person(
        j['id'] as String,
        (j['username'] ?? '') as String,
        j['avatar_url'] as String?,
        (j['shows'] ?? 0) as int,
        (j['episodes'] ?? 0) as int,
        (j['movies'] ?? 0) as int,
      );
}

class CloudState extends ChangeNotifier {
  void ping() => notifyListeners();
}

class Cloud {
  static String url = const String.fromEnvironment('SUPABASE_URL');
  static String anon = const String.fromEnvironment('SUPABASE_KEY');
  static String? token, refresh, uid, username, avatarUrl;
  static late SharedPreferences _p;
  static Timer? _t;
  static final state = CloudState();

  static bool get configured => url.isNotEmpty && anon.isNotEmpty;
  static bool get signedIn => token != null && uid != null;

  static void load(SharedPreferences p) {
    _p = p;
    final u = p.getString('sbUrl');
    final k = p.getString('sbKey');
    if (url.isEmpty && u != null) url = u;
    if (anon.isEmpty && k != null) anon = k;
    token = p.getString('cTok');
    refresh = p.getString('cRef');
    uid = p.getString('cUid');
    username = p.getString('cUser');
    avatarUrl = p.getString('cAvatar');
  }

  static void setServer(String u, String k) {
    url = u.trim().replaceAll(RegExp(r'/+$'), '');
    anon = k.trim();
    _p.setString('sbUrl', url);
    _p.setString('sbKey', anon);
    state.ping();
  }

  static void _persist() {
    void set(String k, String? v) => v == null ? _p.remove(k) : _p.setString(k, v);
    set('cTok', token);
    set('cRef', refresh);
    set('cUid', uid);
    set('cUser', username);
    set('cAvatar', avatarUrl);
    state.ping();
  }

  static Map<String, String> _h({bool auth = true, Map<String, String>? extra}) => {
        'apikey': anon,
        'Authorization': 'Bearer ${(auth && token != null) ? token! : anon}',
        'Content-Type': 'application/json',
        ...?extra,
      };

  static String _err(http.Response r) {
    try {
      final d = jsonDecode(r.body);
      return (d['msg'] ?? d['error_description'] ?? d['message'] ?? d['error'] ?? 'Error ${r.statusCode}').toString();
    } catch (_) {
      return 'Error ${r.statusCode}';
    }
  }

  static Future<bool> _refresh() async {
    if (refresh == null) return false;
    try {
      final r = await http.post(Uri.parse('$url/auth/v1/token?grant_type=refresh_token'),
          headers: _h(auth: false), body: jsonEncode({'refresh_token': refresh}));
      if (r.statusCode != 200) return false;
      final d = jsonDecode(r.body);
      token = d['access_token'] as String?;
      refresh = d['refresh_token'] as String?;
      _persist();
      return token != null;
    } catch (_) {
      return false;
    }
  }

  static Future<http.Response> _call(String method, String path,
      {Object? body, Map<String, String>? headers, List<int>? bytes, bool retry = true}) async {
    final req = http.Request(method, Uri.parse('$url$path'));
    req.headers.addAll(_h(extra: headers));
    if (bytes != null) {
      req.bodyBytes = bytes;
    } else if (body != null) {
      req.body = jsonEncode(body);
    }
    final r = await http.Response.fromStream(await req.send()).timeout(const Duration(seconds: 25));
    if (retry && token != null && (r.statusCode == 401 || (r.statusCode == 400 && r.body.contains('exp')))) {
      if (await _refresh()) {
        return _call(method, path, body: body, headers: headers, bytes: bytes, retry: false);
      }
    }
    return r;
  }

  static void _session(Map<String, dynamic> d, [String? user]) {
    token = d['access_token'] as String?;
    refresh = d['refresh_token'] as String?;
    uid = d['user']?['id'] as String?;
    username = user ?? d['user']?['user_metadata']?['username'] as String?;
    _persist();
  }

  // returns null on success, 'confirm', 'username_taken', or an error message
  static Future<String?> signUp(String email, String pass, String user) async {
    try {
      final chk = await http.get(
          Uri.parse('$url/rest/v1/profiles?username=eq.${Uri.encodeQueryComponent(user)}&select=id'),
          headers: _h(auth: false));
      if (chk.statusCode == 200 && (jsonDecode(chk.body) as List).isNotEmpty) return 'username_taken';
      final r = await http.post(Uri.parse('$url/auth/v1/signup'),
          headers: _h(auth: false),
          body: jsonEncode({'email': email, 'password': pass, 'data': {'username': user}}));
      if (r.statusCode >= 300) return _err(r);
      final d = Map<String, dynamic>.from(jsonDecode(r.body));
      if (d['access_token'] == null) return 'confirm';
      _session(d, user);
      await ensureProfile(user);
      await refreshMe();
      return null;
    } catch (e) {
      return 'Network error';
    }
  }

  static Future<String?> signIn(String email, String pass) async {
    try {
      final r = await http.post(Uri.parse('$url/auth/v1/token?grant_type=password'),
          headers: _h(auth: false), body: jsonEncode({'email': email, 'password': pass}));
      if (r.statusCode != 200) return _err(r);
      final d = Map<String, dynamic>.from(jsonDecode(r.body));
      _session(d);
      final name = username ?? email.split('@').first;
      await ensureProfile(name);
      await refreshMe();
      return null;
    } catch (e) {
      return 'Network error';
    }
  }

  static void signOut() {
    token = null;
    refresh = null;
    uid = null;
    username = null;
    avatarUrl = null;
    _persist();
  }

  static Future<void> ensureProfile(String user) async {
    try {
      await _call('POST', '/rest/v1/profiles',
          body: {'id': uid, 'username': user},
          headers: {'Prefer': 'resolution=merge-duplicates,return=minimal'});
    } catch (_) {}
  }

  static Future<void> refreshMe() async {
    if (!signedIn) return;
    final p = await profile(uid!);
    if (p != null) {
      username = p.username;
      avatarUrl = p.avatar;
      _persist();
    }
  }

  static Future<Person?> profile(String id) async {
    try {
      final r = await _call('GET', '/rest/v1/profiles?id=eq.$id&select=*');
      if (r.statusCode != 200) return null;
      final l = jsonDecode(r.body) as List;
      return l.isEmpty ? null : Person.fromJson(Map<String, dynamic>.from(l.first));
    } catch (_) {
      return null;
    }
  }

  static Future<int> _count(String q) async {
    try {
      final r = await _call('GET', '/rest/v1/follows?$q&select=follower',
          headers: {'Prefer': 'count=exact', 'Range': '0-0'});
      final cr = r.headers['content-range'];
      if (cr == null) return 0;
      return int.tryParse(cr.split('/').last) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<List<int>> counts(String id) async =>
      [await _count('following=eq.$id'), await _count('follower=eq.$id')];

  static Future<bool> isFollowing(String id) async {
    try {
      final r = await _call('GET', '/rest/v1/follows?follower=eq.$uid&following=eq.$id&select=follower');
      return r.statusCode == 200 && (jsonDecode(r.body) as List).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> follow(String id) async {
    try {
      final r = await _call('POST', '/rest/v1/follows',
          body: {'follower': uid, 'following': id}, headers: {'Prefer': 'return=minimal'});
      return r.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> unfollow(String id) async {
    try {
      final r = await _call('DELETE', '/rest/v1/follows?follower=eq.$uid&following=eq.$id');
      return r.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  static Future<List<Person>> search(String q) async {
    try {
      final base = '/rest/v1/profiles?select=*&limit=30';
      final path = q.isEmpty
          ? '$base&order=episodes.desc'
          : '$base&username=ilike.*${Uri.encodeQueryComponent(q)}*';
      final r = await _call('GET', path);
      if (r.statusCode != 200) return [];
      return (jsonDecode(r.body) as List)
          .map((e) => Person.fromJson(Map<String, dynamic>.from(e)))
          .where((p) => p.id != uid)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<Person>> followList(String id, bool followers) async {
    try {
      final r = await _call('GET',
          followers ? '/rest/v1/follows?following=eq.$id&select=follower&limit=100' : '/rest/v1/follows?follower=eq.$id&select=following&limit=100');
      if (r.statusCode != 200) return [];
      final ids = (jsonDecode(r.body) as List).map((e) => (followers ? e['follower'] : e['following']) as String).toList();
      if (ids.isEmpty) return [];
      final p = await _call('GET', '/rest/v1/profiles?id=in.(${ids.join(',')})&select=*');
      if (p.statusCode != 200) return [];
      return (jsonDecode(p.body) as List).map((e) => Person.fromJson(Map<String, dynamic>.from(e))).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<bool> uploadAvatar(Uint8List bytes) async {
    if (!signedIn) return false;
    try {
      final r = await _call('POST', '/storage/v1/object/avatars/$uid.jpg',
          bytes: bytes, headers: {'Content-Type': 'image/jpeg', 'x-upsert': 'true'});
      if (r.statusCode >= 300) return false;
      final u = '$url/storage/v1/object/public/avatars/$uid.jpg?v=${DateTime.now().millisecondsSinceEpoch}';
      final p = await _call('PATCH', '/rest/v1/profiles?id=eq.$uid',
          body: {'avatar_url': u}, headers: {'Prefer': 'return=minimal'});
      if (p.statusCode >= 300) return false;
      avatarUrl = u;
      _persist();
      return true;
    } catch (_) {
      return false;
    }
  }

  static void requestSync(List<int> Function() f) {
    if (!signedIn) return;
    _t?.cancel();
    _t = Timer(const Duration(seconds: 5), () async {
      final v = f();
      try {
        await _call('PATCH', '/rest/v1/profiles?id=eq.$uid',
            body: {'shows': v[0], 'episodes': v[1], 'movies': v[2]},
            headers: {'Prefer': 'return=minimal'});
      } catch (_) {}
    });
  }
}
