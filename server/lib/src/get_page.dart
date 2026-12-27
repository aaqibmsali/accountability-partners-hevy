import 'dart:convert';

/// The one page to share: it leads to the iPhone, Android and browser versions.
String getPage({Uri? iPhone, Uri? android}) {
  String choice(String name, String text, String button, String link) =>
      '<section><h2>$name</h2><p>$text</p>'
      '<a href="${const HtmlEscape(HtmlEscapeMode.attribute).convert(link)}">$button</a></section>';

  return '''
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width">
<title>Get Gym Partners</title>
<style>
body{background:#000;color:#fff;font:17px/1.45 system-ui;margin:0 auto;max-width:480px;padding:56px 20px}
h1{font-size:32px;line-height:1.15;margin:0 0 12px}
h2{font-size:20px;margin:0}
p{color:#98989f;margin:6px 0 16px}
section{background:#1c1c1e;border-radius:8px;margin-top:16px;padding:18px}
a{background:#0074d9;border-radius:8px;color:#fff;display:block;font-weight:600;padding:13px;text-align:center;text-decoration:none}
</style>
</head>
<body>
<h1>Keep a gym streak together</h1>
<p>Gym Partners shows your shared streak on your home screen, from the workouts you log in Hevy.</p>
${[if (iPhone != null) choice('iPhone', 'It installs through Apple\'s TestFlight app. The widget needs iOS 17 or later.', 'Get it for iPhone', '$iPhone'), if (android != null) choice('Android', 'Download the file and open it. Android asks you to allow the install.', 'Download for Android', '$android'), choice('Browser', 'Nothing to install, but no home screen widget.', 'Open in the browser', '/')].join('\n')}
<p style="font-size:14px;margin-top:24px">An independent companion for Hevy, not made or endorsed by Hevy. <a style="background:none;color:#3da5ff;display:inline;font-weight:400;padding:0" href="/privacy">Privacy</a></p>
</body>
</html>
''';
}
