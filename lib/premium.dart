import 'package:flutter/material.dart';

// ───────────── CineVault Premium skin: reusable pieces ─────────────
// Nothing here depends on main.dart, so there is no circular import.

const kGold1 = Color(0xFFFFE3A0);
const kGold2 = Color(0xFFE9A92B);
const kGold3 = Color(0xFFB9791A);

const goldGrad = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [kGold1, kGold2],
);

/// Gold glossy pill button (like "Play" / "View Activity" in the mockup).
class GoldPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool trailingIcon;
  const GoldPill({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.trailingIcon = false,
  });

  @override
  Widget build(BuildContext context) {
    final txt = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: Colors.black,
        fontWeight: FontWeight.w800,
        fontSize: 15,
      ),
    );
    final ic = icon == null ? null : Icon(icon, color: Colors.black, size: 22);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          gradient: goldGrad,
          borderRadius: BorderRadius.circular(26),
          boxShadow: [
            BoxShadow(
              color: kGold2.withOpacity(0.35),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (ic != null && !trailingIcon) ...[ic, const SizedBox(width: 8)],
            Flexible(child: txt),
            if (ic != null && trailingIcon) ...[const SizedBox(width: 8), ic],
          ],
        ),
      ),
    );
  }
}

/// Dark glass pill (like "+ Watchlist" in the mockup).
class GlassPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  const GlassPill({super.key, required this.label, this.icon, this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1B22),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Filter pills (All / Movies / Series / Watchlist).
class PillTabs extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onSelect;
  const PillTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: labels.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final sel = i == index;
          return GestureDetector(
            onTap: () => onSelect(i),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                gradient: sel ? goldGrad : null,
                color: sel
                    ? null
                    : (dark
                          ? const Color(0xFF1B1B22)
                          : const Color(0xFFE9E9EE)),
                borderRadius: BorderRadius.circular(22),
                boxShadow: sel
                    ? [
                        BoxShadow(
                          color: kGold2.withOpacity(0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                labels[i],
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: sel
                      ? Colors.black
                      : (dark ? Colors.white70 : Colors.black87),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Underlined tabs (Videos / Details / Cast ...) with their own state.
class PremiumTabs extends StatefulWidget {
  final List<String> labels;
  final List<Widget> pages;
  const PremiumTabs({super.key, required this.labels, required this.pages});
  @override
  State<PremiumTabs> createState() => _PremiumTabsState();
}

class _PremiumTabsState extends State<PremiumTabs> {
  int i = 0;
  @override
  Widget build(BuildContext context) {
    final th = Theme.of(context);
    final sub = th.brightness == Brightness.dark
        ? Colors.white60
        : Colors.black54;
    final on = th.brightness == Brightness.dark ? Colors.white : Colors.black;
    final cur = i < widget.pages.length ? i : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var k = 0; k < widget.labels.length; k++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => i = k),
                  child: Column(
                    children: [
                      Text(
                        widget.labels[k],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: k == cur ? on : sub,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 3,
                        width: 46,
                        decoration: BoxDecoration(
                          gradient: k == cur ? goldGrad : null,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        Divider(height: 1, color: sub.withOpacity(0.2)),
        const SizedBox(height: 14),
        widget.pages[cur],
      ],
    );
  }
}

// ───────────── Hero wave (curved bottom edge with a gold line) ─────────────
Path _heroPath(Size s, double r) {
  final w = s.width, h = s.height;
  return Path()
    ..moveTo(0, h * 0.05)
    ..cubicTo(w * 0.28, h * -0.01, w * 0.62, h * 0.10, w, h * 0.03)
    ..lineTo(w, h * 0.93)
    ..cubicTo(w * 0.55, h * 0.80, w * 0.25, h * 0.97, 0, h * 0.86)
    ..close();
}

class HeroClipper extends CustomClipper<Path> {
  final double r;
  const HeroClipper({this.r = 34});
  @override
  Path getClip(Size size) => _heroPath(size, r);
  @override
  bool shouldReclip(covariant CustomClipper<Path> old) => false;
}

class GoldWavePainter extends CustomPainter {
  const GoldWavePainter();
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final shader = const LinearGradient(
      colors: [kGold3, kGold1, kGold2, kGold1],
    ).createShader(Rect.fromLTWH(0, 0, w, h));
    Paint line(double sw) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.round
      ..shader = shader;
    final top = Path()
      ..moveTo(0, h * 0.05)
      ..cubicTo(w * 0.28, h * -0.01, w * 0.62, h * 0.10, w, h * 0.03);
    final bottom = Path()
      ..moveTo(w, h * 0.93)
      ..cubicTo(w * 0.55, h * 0.80, w * 0.25, h * 0.97, 0, h * 0.86);
    canvas.drawPath(top, line(3));
    canvas.drawPath(bottom, line(3.4));
    // second, thinner highlight line under the bottom wave
    final bottom2 = Path()
      ..moveTo(w, h * 0.945)
      ..cubicTo(w * 0.55, h * 0.815, w * 0.25, h * 0.985, 0, h * 0.875);
    canvas.drawPath(bottom2, line(1.2)..color = kGold1.withOpacity(0.6));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ───────────── Floating bottom navigation ─────────────
class PremiumNavItem {
  final IconData icon;
  final String label;
  const PremiumNavItem(this.icon, this.label);
}

/// 4 tabs + a raised round search button in the middle.
/// `items` order: left1, left2, right1, right2.  `index` is the index inside `items`
/// (or -1 when none is selected).
class PremiumNavBar extends StatelessWidget {
  final List<PremiumNavItem> items;
  final int index;
  final bool dark;
  final ValueChanged<int> onTap;
  final VoidCallback onSearch;
  const PremiumNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.dark,
    required this.onTap,
    required this.onSearch,
  });

  Widget _item(int k) {
    final sel = k == index;
    final it = items[k];
    final sub = dark ? Colors.white60 : Colors.black54;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(k),
        child: Center(
          child: sel
              ? OverflowBox(
                  maxWidth: 80,
                  maxHeight: 80,
                  child: Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      gradient: goldGrad,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: kGold2.withOpacity(0.45),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(it.icon, color: Colors.black, size: 24),
                        Text(
                          it.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.black,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(it.icon, color: sub, size: 24),
                    const SizedBox(height: 2),
                    Text(
                      it.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: sub,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).padding.bottom;
    return SizedBox(
      height: 112 + inset,
      child: Stack(
        children: [
          Positioned(
            left: 14,
            right: 14,
            bottom: 10 + inset,
            height: 72,
            child: Container(
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF111116) : Colors.white,
                borderRadius: BorderRadius.circular(38),
                border: Border.all(color: kGold2.withOpacity(0.35)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(dark ? 0.6 : 0.14),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  _item(0),
                  _item(1),
                  const SizedBox(width: 78),
                  _item(2),
                  _item(3),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 10 + inset + 72 - 78 + 22,
            left: 0,
            right: 0,
            child: Center(
              child: GestureDetector(
                onTap: onSearch,
                child: Container(
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF2A2A33), Color(0xFF050507)],
                    ),
                    border: Border.all(color: kGold2, width: 2.6),
                    boxShadow: [
                      BoxShadow(
                        color: kGold2.withOpacity(0.4),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.search_rounded,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
