# Spotters

Keep a gym streak with a partner, using the workouts you already log in
[Hevy](https://www.hevyapp.com). Built for [Hevy Labs](https://www.hevyapp.com/labs/).

You each choose how many days a week you'll train. When you **both** reach your
own goal, your shared streak goes up by a week.

It lives on your phone's home screen. The widget shows the streak, both people's
week and what to do next, so you don't need to open the app to check. The app is
there for setting up and for the history.

"Spotters" is a working name.

## The rules

- A week runs Monday to Sunday, in each person's own time zone.
- Any workout logged in Hevy counts. Two on one day count as one day.
- The streak goes up as soon as the second person reaches their goal.
- If either person misses their goal, the streak goes back to zero.
- You have until the end of Monday to log something you forgot last week.
- With a partner, a new goal starts the next Monday.

They live in [`server/lib/src/streak.dart`](server/lib/src/streak.dart).

## Try it without Hevy

With Docker:

```sh
docker compose up --build
```

Open <http://localhost:8080> and connect as "alex". Invite a partner, open the
link in a private window and connect as "sam". On <http://localhost:9090> you can
log workouts for them.

## The Android app and widget

With the server above running, and an Android emulator or a phone plugged in:

```sh
adb reverse tcp:8080 tcp:8080 && adb reverse tcp:9090 tcp:9090
cd app && flutter run
```

For a hosted server, build the app with its address:

```sh
flutter build apk --dart-define=SERVER_URL=https://your-server
```

That build is signed with a debug key. Use your own key before you share it.

The widget comes in two layouts, small and wide, and a taller one fits up to
three partners. It asks the server for news about every 15 minutes, which is the
most often Android allows, and straight away when you tap its refresh button.
Android may wait longer to save battery. There is no iPhone widget yet.

## Connect it to Hevy

1. Create an OAuth app on [developers.hevy.com/apps](https://developers.hevy.com/apps):
   - Redirect URI: `<APP_URL>/auth/callback`
   - Webhook URL: `<APP_URL>/webhook/hevy`
   - Scopes: read workouts and read profile. Nothing that can write.
2. Host the `Dockerfile` with a Postgres database, and set the variables in
   [`server/.env.example`](server/.env.example).

Run one copy of the server. Hevy's refresh tokens work only once, and the server
guards against using one twice within a single process.

## How it works

- `app/` is the Flutter app, for Android and the web.
- `app/android/` also holds the widget, in Kotlin. Android draws widgets itself, so
  they can't be made in Flutter.
- `server/` is a Dart server. It handles Hevy sign-in, reads workouts, works out
  streaks and serves the app. It exists because Hevy's sign-in needs a secret that
  can't be put inside an app.

## Privacy

- It only reads from Hevy.
- For each workout it stores an id, when it started and when it was saved. It
  never stores exercises, weights or notes.
- A partner sees your username, your goal and the days you trained.
- Hevy tokens are encrypted in the database and never reach the browser or the phone.
- "Delete account" removes everything at once.

## Tests

```sh
cd server && TEST_DATABASE_URL=postgresql://localhost/an_empty_database dart test
cd app && flutter test
```

On GitHub, [`server/tool/widget_check.dart`](server/tool/widget_check.dart) also
signs in, adds the widget and uses it on an Android emulator.

This is an independent project, not made or endorsed by Hevy. The look follows
Hevy's app, without its logo. The Figtree font is under the [SIL Open Font License](app/assets/fonts/OFL.txt).
