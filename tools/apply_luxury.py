# FILE NAME: tools/apply_luxury.py   (do NOT put this in patch_android.py)
# Applies the "Luxury Gold" skin to lib/main.dart. Safe to run more than once.
import re, sys

P = 'lib/main.dart'
s = open(P, encoding='utf-8').read().replace('\r\n', '\n')
if "import 'luxury.dart';" in s:
    print('already patched')
    sys.exit(0)

missing = []

def sub(name, pattern, repl, text, fallback=None):
    new, n = re.subn(pattern, repl, text)
    if n == 1:
        return new
    if n == 0 and fallback is not None:
        new2, n2 = re.subn(fallback[0], fallback[1], text)
        if n2 == 1:
            return new2
    missing.append('%s (matched %d times)' % (name, n))
    return text

LUX_DESIGN = "Design('Luxury Gold', Color(0xFFE9B949), Color(0xFF08080A), Color(0xFF16161A), Color(0xFFFAF6EC), Colors.white),"

s = sub('import', r"import 'i18n\.dart';", lambda m: "import 'i18n.dart';\nimport 'luxury.dart';", s)

s = sub('design list', r"([ \t]*Design\('Amoled Cyan'[^\n]*\n)",
        lambda m: m.group(1) + "  " + LUX_DESIGN + "\n", s,
        fallback=(r"(const designs\s*=\s*<Design>\[\s*\n)", lambda m: m.group(1) + "  " + LUX_DESIGN + "\n"))

s = sub('theme', r"(foregroundColor: dark \? Colors\.white : Colors\.black\),)(\s*\);)",
        lambda m: m.group(1)
        + "\n    extensions: d.name == luxName ? [const Lux()] : null,"
        + "\n    filledButtonTheme: d.name == luxName ? luxFilledTheme() : null,"
        + "\n    outlinedButtonTheme: d.name == luxName ? luxOutlinedTheme(d.accent) : null,"
        + "\n    chipTheme: d.name == luxName ? luxChipTheme(d.accent, dark ? d.darkCard : d.lightCard) : null,"
        + m.group(2), s)

s = sub('center button', r"decoration: BoxDecoration\(color: context\.acc, shape: BoxShape\.circle\),\s*child: Icon\(Icons\.add, color: context\.onAcc, size: 30\),",
        lambda m: "decoration: luxCenterDecoration(context),\n                        child: luxCenterIcon(context),", s)

s = sub('bar border', r"Border\(top: BorderSide\(color: context\.sub\.withOpacity\(0\.2\)\)\)",
        lambda m: "Border(top: BorderSide(color: luxBorder(context)))", s)

s = sub('profile', r"final eps = store\.episodesWatched, mv = store\.moviesWatched;",
        lambda m: "if (isLux(c)) return const LuxProfile();\n          " + m.group(0), s)

if missing:
    print('PATCH FAILED. Missing anchors in lib/main.dart:')
    for m in missing:
        print('  - ' + m)
    print('Send me these lines and your lib/main.dart.')
    sys.exit(1)

open(P, 'w', encoding='utf-8').write(s)
print('luxury skin applied')
