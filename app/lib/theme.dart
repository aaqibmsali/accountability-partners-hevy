import 'package:material_ui/material_ui.dart';

const chalk = Color(0xFFEDEFF1);
const ink = Color(0xFF14171A);
const muted = Color(0xFF565E66);
const steel = Color(0xFFB4BBC2);

/// Plate colours: yours are blue, your partner's are red.
const myColor = Color(0xFF1E56C5);
const partnerColor = Color(0xFFCF3030);

const display = TextStyle(
  fontFamily: 'Barlow Condensed',
  fontWeight: FontWeight.w700,
  color: ink,
  height: 1,
);

final appTheme = ThemeData(
  fontFamily: 'Barlow',
  scaffoldBackgroundColor: chalk,
  colorScheme: const ColorScheme.light(
    primary: ink,
    onPrimary: Colors.white,
    secondary: myColor,
    error: partnerColor,
    surface: Colors.white,
    onSurface: ink,
    onSurfaceVariant: muted,
  ),
  textTheme: const TextTheme(
    bodyLarge: TextStyle(fontSize: 18, height: 1.4),
    bodyMedium: TextStyle(fontSize: 16, height: 1.4),
    bodySmall: TextStyle(fontSize: 14, height: 1.35, color: muted),
  ).apply(fontFamily: 'Barlow', bodyColor: ink),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size(48, 52),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      textStyle: const TextStyle(
        fontFamily: 'Barlow',
        fontSize: 17,
        fontWeight: FontWeight.w600,
      ),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      minimumSize: const Size(48, 48),
      textStyle: const TextStyle(
        fontFamily: 'Barlow',
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    ),
  ),
  dialogTheme: DialogThemeData(
    backgroundColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
  ),
);

/// Centres a page and keeps it readable on wide screens.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.onRefresh});

  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        for (final child in children)
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: SizedBox(width: double.infinity, child: child),
            ),
          ),
      ],
    );
    return SafeArea(
      child: onRefresh == null
          ? list
          : RefreshIndicator(onRefresh: onRefresh!, child: list),
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(20), child: child),
      ),
    ),
  );
}

void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
