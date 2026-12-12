# Applies the "Luxury Gold" skin to lib/main.dart. Safe to run more than once.
import re, sys

P = 'lib/main.dart'
s = open(P, encoding='utf-8').read().replace('\r\n', '\n')
if "import 'luxury.dart';" in s:
    print('already patched')
    sys.exit(0)

def once(pattern, repl, text, flags=0):
    new, n = re.subn(pattern, repl, text, count=0, flags=flags)
    if n != 1:
        print('PATCH FAILED: anchor matched %d times for: %s' % (n, pattern[:70]))
        sys.exit(1)
    return new

# 1. import
s = once(r"import 'i18n\.dart';", lambda m: "import 'i18n.dart';\nimport 'luxury.dart';", s)

# 2. new design in the Settings > Design list
s = once(r"(  Design\('Amoled Cyan'[^\n]*\n)",
         lambda m: m.group(1) + "  Design('Luxury Gold', Color(0xFFE9B949), Color(0xFF08080A), Color(0xFF16161A), Color(0xFFFAF6EC), Colors.white),\n", s)

# 3. theme hooks (only active for the luxury design)
s = once(r"(foregroundColor: dark \? Colors\.white : Colors\.black\),)(\s*\);)",
         lambda m: m.group(1)
         + "\n    extensions: d.name == luxName ? [const Lux()] : null,"
         + "\n    filledButtonTheme: d.name == luxName ? luxFilledTheme() : null,"
         + "\n    outlinedButtonTheme: d.name == luxName ? luxOutlinedTheme(d.accent) : null,"
         + "\n    chipTheme: d.name == luxName ? luxChipTheme(d.accent, dark ? d.darkCard : d.lightCard) : null,"
         + m.group(2), s)

# 4. bottom bar: centre search button + gold top border
s = once(r"decoration: BoxDecoration\(color: context\.acc, shape: BoxShape\.circle\),\s*child: Icon\(Icons\.add, color: context\.onAcc, size: 30\),",
         lambda m: "decoration: luxCenterDecoration(context),\n                        child: luxCenterIcon(context),", s)
s = once(r"Border\(top: BorderSide\(color: context\.sub\.withOpacity\(0\.2\)\)\)",
         lambda m: "Border(top: BorderSide(color: luxBorder(context)))", s)

# 5. luxury Profile / Settings hub
s = once(r"final eps = store\.episodesWatched, mv = store\.moviesWatched;",
         lambda m: "if (isLux(c)) return const LuxProfile();\n          " + m.group(0), s)

open(P, 'w', encoding='utf-8').write(s)
print('luxury skin applied')
