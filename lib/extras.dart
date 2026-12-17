import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/widgets.dart' as w;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'strings.dart';

// ───── Languages ─────
const _langs = 'en:English|fa:فارسی|ar:العربية|af:Afrikaans|sq:Shqip|am:አማርኛ|hy:Հայերեն|as:অসমীয়া|ay:Aymara|az:Azərbaycan|bm:Bamanankan|eu:Euskara|be:Беларуская|bn:বাংলা|bho:भोजपुरी|bs:Bosanski|bg:Български|ca:Català|ceb:Cebuano|zh-CN:简体中文|zh-TW:繁體中文|co:Corsu|hr:Hrvatski|cs:Čeština|da:Dansk|dv:ދިވެހި|doi:डोगरी|nl:Nederlands|eo:Esperanto|et:Eesti|ee:Eʋegbe|tl:Filipino|fi:Suomi|fr:Français|fy:Frysk|gl:Galego|ka:ქართული|de:Deutsch|el:Ελληνικά|gn:Guarani|gu:ગુજરાતી|ht:Kreyòl|ha:Hausa|haw:Hawaiʻi|iw:עברית|hi:हिन्दी|hmn:Hmong|hu:Magyar|is:Íslenska|ig:Igbo|ilo:Ilocano|id:Indonesia|ga:Gaeilge|it:Italiano|ja:日本語|jw:Jawa|kn:ಕನ್ನಡ|kk:Қазақ|km:ខ្មែរ|rw:Kinyarwanda|gom:कोंकणी|ko:한국어|kri:Krio|ku:Kurdî|ckb:کوردی سۆرانی|ky:Кыргызча|lo:ລາວ|la:Latina|lv:Latviešu|ln:Lingála|lt:Lietuvių|lg:Luganda|lb:Lëtzebuergesch|mk:Македонски|mai:मैथिली|mg:Malagasy|ms:Melayu|ml:മലയാളം|mt:Malti|mi:Māori|mr:मराठी|lus:Mizo|mn:Монгол|my:မြန်မာ|ne:नेपाली|no:Norsk|ny:Chichewa|or:ଓଡ଼ିଆ|om:Oromoo|ps:پښتو|pl:Polski|pt:Português|pa:ਪੰਜਾਬੀ|qu:Quechua|ro:Română|ru:Русский|sm:Samoa|sa:संस्कृत|gd:Gàidhlig|nso:Sepedi|sr:Српски|st:Sesotho|sn:Shona|sd:سنڌي|si:සිංහල|sk:Slovenčina|sl:Slovenščina|so:Soomaali|es:Español|su:Sunda|sw:Kiswahili|sv:Svenska|tg:Тоҷикӣ|ta:தமிழ்|tt:Татар|te:తెలుగు|th:ไทย|ti:ትግርኛ|ts:Xitsonga|tr:Türkçe|tk:Türkmen|ak:Twi|uk:Українська|ur:اردو|ug:ئۇيغۇرچە|uz:Oʻzbek|vi:Tiếng Việt|cy:Cymraeg|xh:isiXhosa|yi:ייִדיש|yo:Yorùbá|zu:isiZulu';
final languages = [for (final e in _langs.split('|')) e.split(':')];

class L extends ChangeNotifier {
  static final i = L();
  String code = 'en';
  Map<String, String> map = {};
  bool busy = false;
  bool get rtl => const ['fa', 'ar', 'iw', 'ur', 'ps', 'sd', 'ug', 'yi', 'dv', 'ckb'].contains(code);
  String get tmdb => code == 'iw' ? 'he' : code;

  Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    code = p.getString('lang') ?? 'en';
    map = Map<String, String>.from(jsonDecode(p.getString('tr_$code') ?? '{}'));
  }

  /// Returns false if translation failed (no internet).
  Future<bool> set(String c) async {
    busy = true;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    final m = Map<String, String>.from(jsonDecode(p.getString('tr_$c') ?? '{}'));
    var ok = true;
    if (c != 'en') {
      await Future.wait(uiStrings.where((s) => !m.containsKey(s)).map((s) async {
        try {
          final r = await http.get(Uri.https('translate.googleapis.com', '/translate_a/single',
              {'client': 'gtx', 'sl': 'en', 'tl': c, 'dt': 't', 'q': s})).timeout(const Duration(seconds: 15));
          m[s] = (jsonDecode(r.body)[0] as List).map((x) => x[0]).join();
        } catch (_) {
          ok = false;
        }
      }));
    }
    if (ok || m.isNotEmpty) {
      code = c;
      map = m;
      await p.setString('lang', c);
      await p.setString('tr_$c', jsonEncode(m));
    }
    busy = false;
    notifyListeners();
    return ok;
  }
}

String tr(String s) => L.i.map[s] ?? s;

class LangScope extends InheritedNotifier<L> {
  LangScope({super.key, required super.child}) : super(notifier: L.i);
}

/// Replaces Flutter's Text so every known UI string is translated.
class Text extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final bool? softWrap;
  const Text(this.data, {super.key, this.style, this.maxLines, this.overflow, this.textAlign, this.softWrap});
  @override
  Widget build(BuildContext context) {
    context.dependOnInheritedWidgetOfExactType<LangScope>();
    return w.Text(tr(data), style: style, maxLines: maxLines, overflow: overflow, textAlign: textAlign, softWrap: softWrap);
  }
}

const gold = LinearGradient(colors: [Color(0xFFFFE2A0), Color(0xFFD99A2B)]);

// ───── Skins: shape, font, motion, ambience ─────
class Skin {
  final String name;
  final double radius;
  final String? font;
  final int palette, ms;
  final Curve curve;
  final int? motion, fx;
  final String shape;
  final bool? light;
  final Color a, b;
  const Skin(this.name, this.radius, this.font, this.palette, this.ms, this.curve,
      {this.motion, this.fx, this.shape = 'round', this.light, this.a = const Color(0xFFD99A2B), this.b = const Color(0xFFFFE2A0)});
}

const skins = [
  Skin('Classic', 10, null, 0, 350, Curves.easeOutCubic),
  Skin('Neon', 2, null, 5, 500, Curves.easeOutBack),
  Skin('Cinema', 0, 'serif', 2, 900, Curves.easeInOut),
  Skin('Bubble', 28, 'casual', 1, 900, Curves.elasticOut),
  Skin('Terminal', 0, 'monospace', 4, 450, Curves.linear),
  Skin('Premium', 18, null, 6, 420, Curves.easeOutCubic, motion: 0, fx: 0, shape: 'wave', light: true),
  Skin('Neon Vault', 18, null, 7, 500, Curves.easeOutBack, motion: 1, fx: 1, shape: 'round', light: false, a: Color(0xFF9D3CFF), b: Color(0xFFF5B942)),
  Skin('Golden Cinema', 20, null, 8, 800, Curves.easeInOut, motion: 2, fx: 2, shape: 'wave', light: false, a: Color(0xFFF0B232), b: Color(0xFFFFD978)),
  Skin('Crystal White', 16, null, 9, 380, Curves.easeOutCubic, motion: 0, fx: 9, shape: 'round', light: true, a: Color(0xFF5B35D5), b: Color(0xFF9B7BFF)),
  Skin('Crimson Night', 16, null, 10, 500, Curves.easeOutBack, motion: 1, fx: 6, shape: 'wave', light: false, a: Color(0xFFE50914), b: Color(0xFFFF4B4B)),
  Skin('Ocean Depth', 20, null, 11, 380, Curves.easeOutCubic, motion: 0, fx: 3, shape: 'wave', light: false, a: Color(0xFF1E9BFF), b: Color(0xFF35E0FF)),
  Skin('Emerald Luxe', 22, null, 12, 900, Curves.elasticOut, motion: 3, fx: 6, shape: 'round', light: false, a: Color(0xFF14C98B), b: Color(0xFF6FFFD0)),
  Skin('Imperial White', 18, 'serif', 13, 800, Curves.easeInOut, motion: 2, fx: 9, shape: 'wave', light: true, a: Color(0xFFB8801F), b: Color(0xFFF0C96A)),
  Skin('Persian Heritage', 8, 'serif', 14, 800, Curves.easeInOut, motion: 2, fx: 8, shape: 'arch', light: false, a: Color(0xFFE5A93C), b: Color(0xFFFFDD8A)),
  Skin('Romantic Dreams', 26, 'serif', 15, 900, Curves.elasticOut, motion: 3, fx: 5, shape: 'round', light: false, a: Color(0xFFEC3F7A), b: Color(0xFFFF8FB5)),
  Skin('Modern Vision', 24, null, 16, 380, Curves.easeOutCubic, motion: 0, fx: 3, shape: 'round', light: false, a: Color(0xFF7B2FFF), b: Color(0xFFB57BFF)),
  Skin('Action White', 6, null, 17, 450, Curves.linear, motion: 4, fx: 7, shape: 'diag', light: true, a: Color(0xFFE3141E), b: Color(0xFF8A8F99)),
];
int motionOf(int s) => skins[s].motion ?? s;
int fxOf(int s) => skins[s].fx ?? s;
LinearGradient skinGrad(int s) => LinearGradient(colors: [skins[s].b, skins[s].a]);

Widget _motion(int s, Animation<double> a, Curve curve, Widget child) {
  final v = CurvedAnimation(parent: a, curve: curve);
  switch (motionOf(s)) {
    case 1: // slide + zoom
      return SlideTransition(position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(v),
          child: ScaleTransition(scale: Tween(begin: .6, end: 1.0).animate(v), child: child));
    case 2: // cinema curtain
      return AnimatedBuilder(animation: v, child: child,
          builder: (_, c) => ClipRect(child: Align(widthFactor: 1, heightFactor: v.value.clamp(.01, 1.0), child: c)));
    case 3: // elastic pop
      return ScaleTransition(scale: v, child: child);
    case 4: // stepped typing wipe
      return AnimatedBuilder(animation: a, child: child,
          builder: (_, c) => ClipRect(clipper: _Wipe((a.value * 8).ceil() / 8), child: c));
    default:
      return FadeTransition(opacity: a, child: SlideTransition(
          position: Tween(begin: const Offset(0, .08), end: Offset.zero).animate(v), child: child));
  }
}

class _Wipe extends CustomClipper<Rect> {
  final double t;
  _Wipe(this.t);
  @override
  Rect getClip(Size s) => Rect.fromLTWH(0, 0, s.width, s.height * t);
  @override
  bool shouldReclip(_Wipe o) => o.t != t;
}

class SkinTransitions extends PageTransitionsBuilder {
  final int s;
  const SkinTransitions(this.s);
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext c, Animation<double> a, Animation<double> b, Widget child) =>
      _motion(s, a, skins[s].curve, child);
}

ThemeData applySkin(ThemeData t, int s) {
  final k = skins[s];
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(k.radius),
      side: s == 1 || s == 4 || s > 5 ? BorderSide(color: t.colorScheme.primary) : BorderSide.none);
  return t.copyWith(
    textTheme: t.textTheme.apply(fontFamily: k.font),
    primaryTextTheme: t.primaryTextTheme.apply(fontFamily: k.font),
    chipTheme: t.chipTheme.copyWith(shape: shape),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: shape)),
    elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(shape: shape)),
    pageTransitionsTheme: PageTransitionsTheme(builders: {for (final p in TargetPlatform.values) p: SkinTransitions(s)}),
  );
}

/// Entrance + press animation for cards.
class Fx extends StatefulWidget {
  final int skin;
  final VoidCallback onTap;
  final Widget child;
  Fx({required this.skin, required this.onTap, required this.child}) : super(key: ValueKey(skin));
  @override
  State<Fx> createState() => _FxState();
}

class _FxState extends State<Fx> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: Duration(milliseconds: skins[widget.skin].ms))..forward();
  bool down = false;
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: widget.onTap,
        onTapDown: (_) => setState(() => down = true),
        onTapUp: (_) => setState(() => down = false),
        onTapCancel: () => setState(() => down = false),
        child: AnimatedScale(
          scale: down ? const [.96, 1.08, .98, .85, 1.0][motionOf(widget.skin)] : 1,
          duration: const Duration(milliseconds: 160),
          child: AnimatedRotation(
            turns: down && motionOf(widget.skin) == 1 ? .01 : 0,
            duration: const Duration(milliseconds: 160),
            child: AnimatedOpacity(
              opacity: down && motionOf(widget.skin) == 4 ? .3 : 1,
              duration: Duration.zero,
              child: _motion(widget.skin, c, skins[widget.skin].curve, widget.child),
            ),
          ),
        ),
      );
}

/// Moving overlay: glow line, film grain, bubbles, scanlines.
class Ambient extends StatefulWidget {
  final int skin;
  const Ambient(this.skin, {super.key});
  @override
  State<Ambient> createState() => _AmbientState();
}

class _AmbientState extends State<Ambient> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => fxOf(widget.skin) == 0
      ? const SizedBox()
      : IgnorePointer(child: RepaintBoundary(child: CustomPaint(
          size: Size.infinite, painter: _Paint(fxOf(widget.skin), c, Theme.of(context).colorScheme.primary))));
}

class _Paint extends CustomPainter {
  final int s;
  final Animation<double> a;
  final Color col;
  _Paint(this.s, this.a, this.col) : super(repaint: a);
  @override
  void paint(Canvas c, Size z) {
    final t = a.value, p = Paint()..color = col.withOpacity(.12);
    if (s == 1) {
      c.drawRect(Rect.fromLTWH(0, z.height * t, z.width, 3), p..color = col.withOpacity(.5));
    } else if (s == 2) {
      final r = Random((t * 120).floor());
      for (var i = 0; i < 90; i++) {
        c.drawCircle(Offset(r.nextDouble() * z.width, r.nextDouble() * z.height), 1, p..color = col.withOpacity(.35));
      }
    } else if (s == 3) {
      for (var i = 0; i < 12; i++) {
        c.drawCircle(Offset((i * 97 % 100) / 100 * z.width + sin((t + i / 12) * 2 * pi) * 20,
            z.height * (1 - (t + i / 12) % 1)), 8.0 + i % 4 * 7, p);
      }
    } else if (s == 5) {
      for (var i = 0; i < 10; i++) {
        final x = (i * 73 % 100) / 100 * z.width, y = z.height * ((t + i / 10) % 1), r = 5.0 + i % 3 * 3;
        c.drawPath(Path()
          ..moveTo(x, y + r)
          ..cubicTo(x - 2 * r, y - r / 2, x - r / 2, y - r * 1.5, x, y - r / 2)
          ..cubicTo(x + r / 2, y - r * 1.5, x + 2 * r, y - r / 2, x, y + r), p..color = col.withOpacity(.22));
      }
    } else if (s == 6 || s == 7) {
      p..style = PaintingStyle.stroke..strokeWidth = s == 6 ? 2 : 10;
      for (var i = 0; i < 3; i++) {
        final d = sin(t * 2 * pi + i) * 30;
        if (s == 6) {
          c.drawPath(Path()
            ..moveTo(0, z.height * (.7 + i * .1))
            ..cubicTo(z.width * .3, z.height * .6 + d, z.width * .7, z.height * .95 - d, z.width, z.height * (.65 + i * .1)), p);
        } else {
          c.drawLine(Offset(z.width - 90 + i * 30 + d, 0), Offset(z.width + i * 30 + d, 90), p);
          c.drawLine(Offset(i * 30 + d - 40, z.height - 90), Offset(i * 30 + d + 50, z.height), p);
        }
      }
    } else if (s == 8) {
      p..style = PaintingStyle.stroke..strokeWidth = 1.2..color = col.withOpacity(.45);
      for (final o in [Offset.zero, Offset(z.width, 0), Offset(0, z.height), Offset(z.width, z.height)]) {
        for (var k = 0; k < 8; k++) {
          final ang = k * pi / 4 + t * pi / 4;
          c.drawCircle(o + Offset(cos(ang), sin(ang)) * 26, 22, p);
        }
      }
      c.drawRect((Offset.zero & z).deflate(3), p);
    } else if (s == 9) {
      for (var i = 0; i < 18; i++) {
        final o = Offset((i * 61 % 100) / 100 * z.width, (i * 37 % 100) / 100 * z.height);
        final double r = 4.0 * max<double>(0.0, sin((t * 4 + i / 7) * pi));
        c.drawLine(o - Offset(r, 0), o + Offset(r, 0), p..color = col.withOpacity(.5));
        c.drawLine(o - Offset(0, r), o + Offset(0, r), p);
      }
    } else {
      for (var y = t * 48 % 6; y < z.height; y += 6) {
        c.drawRect(Rect.fromLTWH(0, y, z.width, 1), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Paint o) => o.s != s || o.col != col;
}

Path _hero(Size s, String k) {
  final w = s.width, h = s.height;
  switch (k) {
    case 'wave':
      return Path()..moveTo(0, 14)..cubicTo(w * .3, -8, w * .65, 34, w, 6)..lineTo(w, h - 44)
        ..cubicTo(w * .65, h + 14, w * .3, h - 36, 0, h - 10)..close();
    case 'arch':
      return Path()..moveTo(6, h - 6)..lineTo(6, h * .3)..quadraticBezierTo(8, h * .1, w * .28, h * .09)
        ..quadraticBezierTo(w * .45, h * .08, w / 2, 0)..quadraticBezierTo(w * .55, h * .08, w * .72, h * .09)
        ..quadraticBezierTo(w - 8, h * .1, w - 6, h * .3)..lineTo(w - 6, h - 6)..close();
    case 'diag':
      return Path()..moveTo(0, 0)..lineTo(w, 0)..lineTo(w, h - 48)..lineTo(0, h - 6)..close();
    default:
      return Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & s).deflate(10), const Radius.circular(24)));
  }
}

class HeroClip extends CustomClipper<Path> {
  final String k;
  HeroClip(this.k);
  @override
  Path getClip(Size s) => _hero(s, k);
  @override
  bool shouldReclip(HeroClip o) => o.k != k;
}

class HeroEdge extends CustomPainter {
  final int s;
  HeroEdge(this.s);
  @override
  void paint(Canvas c, Size z) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..shader = skinGrad(s).createShader(Offset.zero & z);
    final path = _hero(z, skins[s].shape);
    c.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 8..color = skins[s].a.withOpacity(.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    c.drawPath(path, p);
  }

  @override
  bool shouldRepaint(HeroEdge o) => o.s != s;
}
