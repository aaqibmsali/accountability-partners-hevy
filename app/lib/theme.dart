import 'package:material_ui/material_ui.dart';

// The colours of Hevy's dark theme.
const background = Color(0xFF000000);
const surface = Color(0xFF1C1C1E);
const raised = Color(0xFF2C2C2E);
const line = Color(0xFF2C2C2E);
const blue = Color(0xFF008BFF);
const muted = Color(0xFF98989F);
const danger = Color(0xFFFF453A);
const flame = Color(0xFFFF6B2C);

/// Hevy marks a finished set with a green row. We mark a finished goal.
const doneRow = Color(0xFF17330F);
const doneCheck = Color(0xFF4CAF1E);

/// The background of Hevy's share cards.
const navy = Color(0xFF020A1C);

const _radius = BorderRadius.all(Radius.circular(8));

const pageTitle = TextStyle(fontSize: 22, fontWeight: FontWeight.w600);
const sectionTitle = TextStyle(fontSize: 17, fontWeight: FontWeight.w600);
const label = TextStyle(fontSize: 13, color: muted);

const _buttonText = TextStyle(
  fontFamily: 'Figtree',
  fontSize: 16,
  fontWeight: FontWeight.w500,
);

final appTheme = ThemeData(
  brightness: Brightness.dark,
  fontFamily: 'Figtree',
  scaffoldBackgroundColor: background,
  colorScheme: const ColorScheme.dark(
    primary: blue,
    onPrimary: Colors.white,
    secondary: blue,
    onSecondary: Colors.white,
    error: danger,
    surface: surface,
    onSurface: Colors.white,
    onSurfaceVariant: muted,
  ),
  textTheme: const TextTheme(
    bodyLarge: TextStyle(fontSize: 17, height: 1.45),
    bodyMedium: TextStyle(fontSize: 16, height: 1.4),
  ).apply(fontFamily: 'Figtree', bodyColor: Colors.white),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(46),
      shape: const RoundedRectangleBorder(borderRadius: _radius),
      textStyle: _buttonText,
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      minimumSize: const Size(48, 46),
      textStyle: _buttonText,
    ),
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: surface,
    surfaceTintColor: Colors.transparent,
    centerTitle: true,
    titleTextStyle: TextStyle(
      color: Colors.white,
      fontFamily: 'Figtree',
      fontSize: 17,
      fontWeight: FontWeight.w500,
    ),
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: Color(0xFF151517),
    showDragHandle: true,
    dragHandleColor: Color(0xFF8E8E93),
    constraints: BoxConstraints(maxWidth: 520),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
  ),
  snackBarTheme: const SnackBarThemeData(
    backgroundColor: raised,
    contentTextStyle: TextStyle(
      fontFamily: 'Figtree',
      fontSize: 15,
      color: Colors.white,
    ),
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
      color: surface,
      borderRadius: _radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(14), child: child),
      ),
    ),
  );
}

/// The grey button that sits below or beside a blue one.
class GreyButton extends StatelessWidget {
  const GreyButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.color = Colors.white,
  });

  final String text;
  final VoidCallback? onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: raised,
      foregroundColor: color,
    ),
    child: Text(text),
  );
}

/// Asks before something is deleted. Hevy stacks the choices in its dialogs.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String text,
  required String delete,
  required String keep,
}) async {
  final sure = await showDialog<bool>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      constraints: const BoxConstraints(maxWidth: 340),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, textAlign: TextAlign.center, style: sectionTitle),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            GreyButton(
              text: delete,
              color: danger,
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 10),
            GreyButton(
              text: keep,
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    ),
  );
  return sure ?? false;
}

/// A sheet from the bottom of the screen, with a centred title.
Future<void> showSheet(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, textAlign: TextAlign.center, style: sectionTitle),
          const SizedBox(height: 20),
          Builder(builder: builder),
        ],
      ),
    ),
  ),
);

void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
