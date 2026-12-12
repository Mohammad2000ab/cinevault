import 'package:flutter/material.dart';

import 'cloud.dart';
import 'i18n.dart';
import 'main.dart';

const luxName = 'Luxury Gold';
const luxGoldLight = Color(0xFFF7D774);
const luxGoldDark = Color(0xFFC48A2A);

class Lux extends ThemeExtension<Lux> {
  const Lux();
  @override
  Lux copyWith() => const Lux();
  @override
  Lux lerp(ThemeExtension<Lux>? other, double t) => const Lux();
}

bool isLux(BuildContext c) => Theme.of(c).extension<Lux>() != null;

FilledButtonThemeData luxFilledTheme() => FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        shadowColor: Colors.transparent,
        foregroundColor: Colors.black,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ).copyWith(
        backgroundBuilder: (context, states, child) => DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: states.contains(WidgetState.disabled)
                  ? [Colors.grey.shade700, Colors.grey.shade800]
                  : const [luxGoldLight, luxGoldDark],
            ),
            borderRadius: BorderRadius.circular(40),
            boxShadow: [BoxShadow(color: luxGoldDark.withOpacity(0.35), blurRadius: 12, offset: const Offset(0, 4))],
          ),
          child: child,
        ),
      ),
    );

OutlinedButtonThemeData luxOutlinedTheme(Color accent) => OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: accent,
        side: BorderSide(color: accent.withOpacity(0.6)),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      ),
    );

ChipThemeData luxChipTheme(Color accent, Color card) => ChipThemeData(
      shape: StadiumBorder(side: BorderSide(color: accent.withOpacity(0.45))),
      backgroundColor: card,
    );

Decoration luxCenterDecoration(BuildContext c) {
  if (!isLux(c)) return BoxDecoration(color: c.acc, shape: BoxShape.circle);
  return BoxDecoration(
    color: const Color(0xFF0B0B0D),
    shape: BoxShape.circle,
    border: Border.all(color: luxGoldLight, width: 2.5),
    boxShadow: [BoxShadow(color: luxGoldDark.withOpacity(0.55), blurRadius: 16)],
  );
}

Widget luxCenterIcon(BuildContext c) => isLux(c)
    ? const Icon(Icons.search, color: luxGoldLight, size: 26)
    : Icon(Icons.add, color: c.onAcc, size: 30);

Color luxBorder(BuildContext c) => isLux(c) ? luxGoldDark.withOpacity(0.6) : c.sub.withOpacity(0.2);

class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final shader = LinearGradient(
      colors: [luxGoldDark.withOpacity(0), luxGoldLight, luxGoldDark.withOpacity(0)],
    ).createShader(Offset.zero & s);
    for (int i = 0; i < 3; i++) {
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 - i * 0.6
        ..shader = shader;
      final dy = i * 9.0;
      final path = Path()
        ..moveTo(0, s.height * 0.75 + dy)
        ..cubicTo(s.width * 0.25, s.height * 0.05 + dy, s.width * 0.6, s.height * 1.15 + dy, s.width, s.height * 0.25 + dy);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String value, label;
  const _Stat(this.icon, this.value, this.label);
  @override
  Widget build(BuildContext c) => Expanded(
        child: Column(children: [
          Icon(icon, color: luxGoldLight, size: 22),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: c.sub)),
        ]),
      );
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  const _Tile(this.icon, this.title, this.onTap);
  @override
  Widget build(BuildContext c) => GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            color: c.crd,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: luxGoldDark.withOpacity(0.28)),
          ),
          child: Row(children: [
            Icon(icon, color: luxGoldLight),
            const SizedBox(width: 14),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
            Icon(Icons.chevron_right, color: c.sub),
          ]),
        ),
      );
}

class LuxProfile extends StatelessWidget {
  const LuxProfile({super.key});

  void _page(BuildContext c, String title, Widget body) => Navigator.push(
      c, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: Text(title)), body: body)));

  @override
  Widget build(BuildContext c) {
    final eps = store.episodesWatched, mv = store.moviesWatched;
    final mins = eps * 42 + mv * 110;
    final xp = eps * 10 + mv * 25;
    return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
      Row(children: [
        const Spacer(),
        IconButton(
          icon: const Icon(Icons.settings),
          onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const SettingsPage())),
        ),
      ]),
      Center(
        child: GestureDetector(
          onTap: () => pickAvatar(c),
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [luxGoldLight, luxGoldDark]),
            ),
            child: Avatar(r: 50, bytes: store.avatar, url: Cloud.avatarUrl),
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
          child: Text(store.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        ),
      ),
      const SizedBox(height: 2),
      Center(
        child: Text(
          Cloud.signedIn && Cloud.username != null
              ? '@${Cloud.username}'
              : c.tr('level_xp', {'l': xp ~/ 500 + 1, 'xp': xp}),
          style: const TextStyle(color: luxGoldLight),
        ),
      ),
      const SizedBox(height: 20),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
        decoration: BoxDecoration(
          color: c.crd,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: luxGoldDark.withOpacity(0.55)),
          boxShadow: [BoxShadow(color: luxGoldDark.withOpacity(0.12), blurRadius: 18)],
        ),
        child: Row(children: [
          _Stat(Icons.schedule, '${(mins / 60).round()}h', c.tr('watch_time')),
          Container(width: 1, height: 44, color: luxGoldDark.withOpacity(0.35)),
          _Stat(Icons.movie_outlined, '$mv', c.tr('tab_movies')),
          Container(width: 1, height: 44, color: luxGoldDark.withOpacity(0.35)),
          _Stat(Icons.live_tv, '$eps', c.tr('episodes')),
        ]),
      ),
      const SizedBox(height: 18),
      Center(
        child: FilledButton(
          onPressed: () => _page(c, c.tr('my_shows'), const MyShowsPage()),
          child: Text(c.tr('my_shows')),
        ),
      ),
      const SizedBox(height: 22),
      _Tile(Icons.bookmark_outline, c.tr('watchlist'),
          () => _page(c, c.tr('watchlist'), ItemGrid(store.items(status: 'watchlist')))),
      _Tile(Icons.collections_bookmark_outlined, c.tr('tab_cols'),
          () => _page(c, c.tr('tab_cols'), const MyShowsPage())),
      if (Cloud.signedIn)
        _Tile(Icons.person_search, c.tr('find_people'),
            () => Navigator.push(c, MaterialPageRoute(builder: (_) => const PeoplePage())))
      else
        _Tile(Icons.login, c.tr('sign_in'),
            () => Navigator.push(c, MaterialPageRoute(builder: (_) => const AuthPage()))),
      _Tile(Icons.language, c.tr('language'), () => pickLanguage(c)),
      _Tile(Icons.settings_outlined, c.tr('settings'),
          () => Navigator.push(c, MaterialPageRoute(builder: (_) => const SettingsPage()))),
      const SizedBox(height: 10),
      SizedBox(height: 90, child: CustomPaint(painter: _WavePainter(), size: Size.infinite)),
    ]);
  }
}
