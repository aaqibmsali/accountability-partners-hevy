import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'connect_page.dart';
import 'goal_picker.dart';
import 'home_page.dart';
import 'theme.dart';

void main() => runApp(
  App(
    api: Api(http.Client(), Uri.base),
    startUri: Uri.base,
    timeZone: () async => (await FlutterTimezone.getLocalTimezone()).identifier,
    open: (path) =>
        launchUrl(Uri.base.resolve(path), webOnlyWindowName: '_self'),
  ),
);

class App extends StatelessWidget {
  const App({
    super.key,
    required this.api,
    required this.startUri,
    required this.timeZone,
    required this.open,
  });

  final Api api;

  /// The address the app was opened with. It can carry an invite.
  final Uri startUri;
  final Future<String> Function() timeZone;

  /// Leaves the app for another address on the same server.
  final ValueChanged<String> open;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Spotters',
    theme: appTheme,
    home: _Start(app: this),
  );
}

/// Decides which page to show, and holds the data they share.
class _Start extends StatefulWidget {
  const _Start({required this.app});

  final App app;

  @override
  State<_Start> createState() => _StartState();
}

class _StartState extends State<_Start> {
  late final AppLifecycleListener _lifecycle;
  late final String? _invite = widget.app.startUri.queryParameters['invite'];

  bool _loading = true;
  Home? _home;
  String? _inviteFrom;
  String? _problem;

  Api get _api => widget.app.api;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    if (widget.app.startUri.queryParameters['signin'] == 'failed') {
      _problem = 'Hevy didn\'t connect. Try again, and choose to allow access.';
    }
    _load();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_invite case final code?) {
      try {
        _inviteFrom = await _api.inviteFrom(code);
      } on ApiError catch (error) {
        _problem ??= error.message;
      }
    }
    try {
      // First the time zone, so the week starts on the right day.
      await _api.setTimeZone(await widget.app.timeZone());
      _home = await _api.home();
      _tellProblem();
    } on ApiError catch (error) {
      if (!error.signedOut) _problem = error.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Someone who is already signed in gets the problem as a short message.
  void _tellProblem() {
    final problem = _problem;
    if (problem == null || !mounted) return;
    _problem = null;
    showMessage(context, problem);
  }

  Future<void> _refresh() async {
    if (_home == null) return;
    try {
      final home = await _api.home();
      if (mounted) setState(() => _home = home);
    } on ApiError catch (error) {
      if (!mounted) return;
      if (error.signedOut) {
        setState(() => _home = null);
      } else {
        showMessage(context, error.message);
      }
    }
  }

  void _connect() => widget.app.open(
    _invite == null
        ? '/auth/login'
        : '/auth/login?invite=${Uri.encodeQueryComponent(_invite)}',
  );

  Future<void> _saveFirstGoal(int days) async {
    try {
      await _api.setGoal(days);
      await _refresh();
    } on ApiError catch (error) {
      if (mounted) showMessage(context, error.message);
    }
  }

  Future<void> _acceptInvite() async {
    try {
      await _api.acceptInvite(_invite!);
      widget.app.open('/'); // Leaves the used invite out of the address.
    } on ApiError catch (error) {
      if (!mounted) return;
      showMessage(context, error.message);
      setState(() => _inviteFrom = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final home = _home;
    if (home == null) {
      return ConnectPage(
        onConnect: _connect,
        inviteFrom: _inviteFrom,
        problem: _problem,
      );
    }
    if (home.thisWeek.goal == null) {
      return Scaffold(
        body: PageBody(
          children: [
            const Text('Spotters', style: pageTitle),
            const SizedBox(height: 72),
            const Text(
              'How many days a week will you train?',
              style: TextStyle(
                fontSize: 28,
                height: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 24),
            GoalPicker(
              initial: 3,
              onSave: _saveFirstGoal,
              note:
                  'Any workout logged in Hevy counts, and two on one day count '
                  'as one. Your partner sets their own goal.',
            ),
          ],
        ),
      );
    }
    return HomePage(
      api: _api,
      home: home,
      onRefresh: _refresh,
      onReconnect: _connect,
      onSignedOut: () => widget.app.open('/'),
      inviteFrom: _inviteFrom,
      onAcceptInvite: _acceptInvite,
      onDismissInvite: () => widget.app.open('/'),
    );
  }
}
