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
  const Skin(this.name, this.radius, this.font, this.palette, this.ms, this.curve);
}

const skins = [
  Skin('Classic', 10, null, 0, 350, Curves.easeOutCubic),
  Skin('Neon', 2, null, 5, 500, Curves.easeOutBack),
  Skin('Cinema', 0, 'serif', 2, 900, Curves.easeInOut),
  Skin('Bubble', 28, 'casual', 1, 900, Curves.elasticOut),
  Skin('Terminal', 0, 'monospace', 4, 450, Curves.linear),
  Skin('Premium', 18, null, 6, 420, Curves.easeOutCubic),
];

Widget _motion(int s, Animation<double> a, Curve curve, Widget child) {
  final v = CurvedAnimation(parent: a, curve: curve);
  switch (s) {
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
      side: s == 1 || s == 4 ? BorderSide(color: t.colorScheme.primary) : BorderSide.none);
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
          scale: down ? const [.96, 1.08, .98, .85, 1.0, .94][widget.skin] : 1,
          duration: const Duration(milliseconds: 160),
          child: AnimatedRotation(
            turns: down && widget.skin == 1 ? .01 : 0,
            duration: const Duration(milliseconds: 160),
            child: AnimatedOpacity(
              opacity: down && widget.skin == 4 ? .3 : 1,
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
  Widget build(BuildContext context) => widget.skin == 0 || widget.skin == 5
      ? const SizedBox()
      : IgnorePointer(child: RepaintBoundary(child: CustomPaint(
          size: Size.infinite, painter: _Paint(widget.skin, c, Theme.of(context).colorScheme.primary))));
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
    } else {
      for (var y = t * 48 % 6; y < z.height; y += 6) {
        c.drawRect(Rect.fromLTWH(0, y, z.width, 1), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Paint o) => o.s != s || o.col != col;
}

Path _wave(Size s, bool top) => top
    ? (Path()..moveTo(0, 14)..cubicTo(s.width * .3, -8, s.width * .65, 34, s.width, 6))
    : (Path()..moveTo(s.width, s.height - 44)..cubicTo(s.width * .65, s.height + 14, s.width * .3, s.height - 36, 0, s.height - 10));

class WaveClip extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => _wave(s, true)
    ..lineTo(s.width, s.height - 44)
    ..cubicTo(s.width * .65, s.height + 14, s.width * .3, s.height - 36, 0, s.height - 10)
    ..close();
  @override
  bool shouldReclip(WaveClip o) => false;
}

class GoldWave extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..shader = gold.createShader(Offset.zero & s);
    c.drawPath(_wave(s, true), p);
    c.drawPath(_wave(s, false), p);
  }

  @override
  bool shouldRepaint(GoldWave o) => false;
}
