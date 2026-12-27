import 'dart:convert';

/// The privacy notice that Hevy's developer terms ask for. Keep it the same as
/// what the server does: see `Service.checkConnections`.
String privacyPage({String? operator, String? email}) {
  final escape = const HtmlEscape().convert;
  final who = operator == null
      ? 'the developer of the '
            '<a href="https://github.com/aaqibmsali/accountability-partners-hevy">'
            'project on GitHub</a>'
      : escape(operator);
  final contact = email == null
      ? 'You can reach us through the '
            '<a href="https://github.com/aaqibmsali/accountability-partners-hevy/issues">'
            'project on GitHub</a>. That page is public, so leave out anything '
            'private.'
      : 'Write to <a href="mailto:${escape(email)}">${escape(email)}</a>.';

  return '''
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width">
<title>Gym Partners: privacy</title>
<style>
body{background:#000;color:#fff;font:17px/1.5 system-ui;margin:0 auto;max-width:640px;padding:40px 20px 72px}
h1{font-size:32px;line-height:1.15;margin:0 0 12px}
h2{font-size:20px;margin:32px 0 8px}
p,ul{margin:0 0 12px}
ul{padding-left:22px}
a{color:#3da5ff}
</style>
</head>
<body>
<h1>Privacy</h1>
<p>Gym Partners keeps a gym streak between you and people you choose, from the workouts you log in Hevy. It is run by $who. It is an independent companion app, and Hevy does not operate, sponsor or endorse it.</p>

<h2>What we read from Hevy</h2>
<p>Only after you connect, and only to read. We can't change anything in your Hevy account.</p>
<ul>
<li>Your Hevy user ID and username.</li>
<li>For each workout: its ID, when it started and when it was saved. Hevy sends us the rest of the workout too, and we throw that away without storing it.</li>
<li>Permission keys from Hevy, which we store encrypted.</li>
</ul>
<p>When you first connect, we read the last 14 days. If you connect again after disconnecting, we go back to when you paired with your partners, so that your streaks return.</p>

<h2>What else we keep</h2>
<p>Your weekly goal, your time zone, who your partners are, and a sign-in key for each browser or phone you use. In a browser that key is a cookie. We use no other cookies, no ads and no trackers.</p>

<h2>Who sees it</h2>
<p>Each partner you accept sees your username, your goal, the days you trained and your shared streak. They never see your exercises, weights or notes. To stop sharing with someone, open that partner in the app and choose Stop training.</p>
<p>The company that hosts our server and database stores the data for us. It may be in another country than you. We don't sell your data, use it for ads or statistics, or give it to AI services.</p>

<h2>Why we may use it</h2>
<p>To run the streaks you asked for. Showing your training days to a partner depends on your choice to invite them or to accept their invite.</p>

<h2>How long we keep it</h2>
<ul>
<li>As long as you use the app.</li>
<li>You can delete everything at once in the app, under Account, Delete account.</li>
<li>You can also disconnect in Hevy, in your profile settings under Apps and AI plugins. We notice that within a day, and then delete your workout data and permission keys. We keep your username, goal and partners for 7 more days in case you connect again, and then delete them too.</li>
<li>Copies in our host's backups disappear when those backups expire.</li>
</ul>

<h2>Your rights</h2>
<p>You can ask for a copy of your data, or to have it corrected or deleted. $contact You can also complain to the data protection authority where you live.</p>

<h2>Age</h2>
<p>Gym Partners is for people aged 16 or over.</p>

<p style="color:#98989f;margin-top:32px">Last changed on 24 December 2026.</p>
</body>
</html>
''';
}
