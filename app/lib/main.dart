import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'connect_page.dart';
import 'goal_picker.dart';
import 'home_page.dart';
import 'phone.dart';
import 'theme.dart';

/// Where a phone finds the server. A browser is already on it.
const _serverUrl = String.fromEnvironment(
  'SERVER_URL',
  defaultValue: 'http://localhost:8080',
);

void main() {
  final server = kIsWeb ? Uri.base : Uri.parse(_serverUrl);
  runApp(
    App(
      api: Api(http.Client(), server),
      startUri: server,
      phone: kIsWeb ? null : const Phone(_serverUrl),
      timeZone: () async =>
          (await FlutterTimezone.getLocalTimezone()).identifier,
      open: (path) => launchUrl(
        server.resolve(path),
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_self',
      ),
    ),
  );
}

class App extends StatelessWidget {
  const App({
    super.key,
    required this.api,
    required this.startUri,
    required this.timeZone,
    required this.open,
    this.phone,
  });

  final Api api;

  /// The address the app was opened with. It can carry an invite.
  final Uri startUri;
  final Future<String> Function() timeZone;

  /// Leaves the app for another address on the same server.
  final ValueChanged<String> open;

  /// Null in a browser.
  final Phone? phone;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Gym Partners',
    debugShowCheckedModeBanner: false,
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

  static const _notConnected =
      'Hevy didn\'t connect. Try again, and choose to allow access.';

  bool _loading = true;
  Home? _home;
  String? _inviteFrom;
  String? _problem;
  bool _canAddWidget = false;
  bool _started = false;

  /// Tapped on the widget, and waiting for the app to be ready.
  Uri? _widgetLink;

  Api get _api => widget.app.api;
  Phone? get _phone => widget.app.phone;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    if (widget.app.startUri.queryParameters['signin'] == 'failed') {
      _problem = _notConnected;
    }
    _start();
  }

  Future<void> _start() async {
    await _phone?.start(_api, _openLink);
    await _load();
    _started = true;
    _openFromWidget();
  }

  void _openLink(Uri link) {
    if (link.host == 'signed-in') {
      _finishSignIn(link);
    } else {
      _widgetLink = link;
      if (_started) _openFromWidget();
    }
  }

  /// Goes to the part of the widget that was tapped.
  void _openFromWidget() {
    final link = _widgetLink;
    final home = _home;
    _widgetLink = null;
    if (link == null || home?.thisWeek.goal == null || !mounted) return;
    Navigator.popUntil(context, (route) => route.isFirst);
    final page = _homePage(home!);
    if (link.host == 'invite') {
      page.invite(context);
    } else if (link.host == 'pair') {
      final id = int.tryParse(link.pathSegments.firstOrNull ?? '');
      final pair = home.pairs.where((pair) => pair.id == id).firstOrNull;
      if (pair != null) page.openPair(context, pair);
    }
  }

  Future<void> _finishSignIn(Uri link) async {
    setState(() {
      _loading = true;
      _problem = null;
    });
    try {
      if (!await _phone!.finishSignIn(_api, link)) _problem = _notConnected;
    } on ApiError catch (error) {
      _problem = error.message;
    }
    await _load();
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
      await _checkWidget();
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

  /// Gives the home screen widget the same news as the app.
  Future<void> _checkWidget() async {
    final phone = _phone;
    if (phone == null) return;
    await phone.updateWidget();
    _canAddWidget = await phone.canAddWidget();
  }

  Future<void> _refresh() async {
    if (_home == null) return;
    try {
      final home = await _api.home();
      await _checkWidget();
      if (mounted) setState(() => _home = home);
    } on ApiError catch (error) {
      if (!mounted) return;
      if (error.signedOut) {
        await _signedOut();
      } else {
        showMessage(context, error.message);
      }
    }
  }

  Future<void> _connect() async {
    final phone = _phone;
    if (phone != null) {
      final link = await phone.signIn(widget.app.open);
      if (link != null) await _finishSignIn(link);
      return;
    }
    widget.app.open(
      _invite == null
          ? '/auth/login'
          : '/auth/login?invite=${Uri.encodeQueryComponent(_invite)}',
    );
  }

  void _openPrivacy() => widget.app.open('/privacy');

  Future<void> _signedOut() async {
    await _phone?.signOut(_api);
    if (mounted) setState(() => _home = null);
  }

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
        onPrivacy: _openPrivacy,
        inviteFrom: _inviteFrom,
        problem: _problem,
      );
    }
    if (home.thisWeek.goal == null) {
      return Scaffold(
        body: PageBody(
          children: [
            const Text('Gym Partners', style: pageTitle),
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
    return _homePage(home);
  }

  HomePage _homePage(Home home) => HomePage(
    api: _api,
    home: home,
    onRefresh: _refresh,
    onReconnect: _connect,
    onSignedOut: _signedOut,
    onPrivacy: _openPrivacy,
    onGetPhoneApp: _phone == null ? () => widget.app.open('/get') : null,
    suggestWidget: _canAddWidget,
    onAddWidget: _phone?.addsWidget ?? false ? _phone?.addWidget : null,
    inviteFrom: _inviteFrom,
    onAcceptInvite: _acceptInvite,
    onDismissInvite: () => widget.app.open('/'),
  );
}
