# Spotters

Keep a gym streak with a partner, using the workouts you already log in
[Hevy](https://www.hevyapp.com). Built for [Hevy Labs](https://www.hevyapp.com/labs/).

You each choose how many days a week you'll train. When you **both** reach your
own goal, your shared streak goes up by a week.

It lives on your phone's home screen. The widget shows your week and every streak,
so you don't need to open the app to check. The app is there for setting up and
for the history.

"Spotters" is a working name. It is an independent companion app, not made or
endorsed by Hevy.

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

## The phone apps and widgets

With the server above running, on an iPhone simulator use `cd app && flutter run`.
On an Android emulator or a phone that is plugged in:

```sh
adb reverse tcp:8080 tcp:8080 && adb reverse tcp:9090 tcp:9090
cd app && flutter run
```

The widget has three sizes. The square one has several faces, and a tap rolls to
the next: the streak that needs you most, your week, all streaks and your month.
The wide one shows your week beside three streaks. The large one adds this week's
calendar, and what each streak is waiting for. An hourglass means that nobody can
skip another day.

The server works out what the widgets say, in
[`server/lib/src/widget.dart`](server/lib/src/widget.dart), so both phones agree.
Android asks for news about every 15 minutes, the most often it allows. iOS decides
for itself, usually a few times an hour at most. Opening the app updates it at once.

## Connect it to Hevy

1. Create an OAuth app on [developers.hevy.com/apps](https://developers.hevy.com/apps):
   - Redirect URI: `<APP_URL>/auth/callback`
   - Webhook URL: `<APP_URL>/webhook/hevy`
   - Scopes: read workouts and read profile. Nothing that can write.
2. Host the `Dockerfile` with a Postgres database, and set the variables in
   [`server/.env.example`](server/.env.example).

Run one copy of the server. Hevy's refresh tokens work only once, and the server
guards against using one twice within a single process.

## Share it

Send people to `<APP_URL>/get`. It leads to the iPhone, Android and browser
versions. Until Hevy has reviewed the app, only 10 Hevy accounts can connect.

The **Release** workflow makes the phone versions. It sends the iPhone app to
TestFlight and puts `spotters.apk` on the releases page. To set it up once:

1. On [developer.apple.com](https://developer.apple.com/account/resources/identifiers/list),
   under Identifiers, add the app group `group.com.aaqibsali.spotters`. Then add the
   app IDs `com.aaqibsali.spotters` and `com.aaqibsali.spotters.widget`. Turn on
   App Groups for both and choose that group.
2. On [appstoreconnect.apple.com](https://appstoreconnect.apple.com/apps), add an
   app with the bundle ID `com.aaqibsali.spotters`.
3. There, under Users and Access > Integrations, make a team key with the Admin
   role. Apple's cloud signing needs that role.
4. Make a key for signing the Android app, and keep a copy. Without it, people
   can't update the app they have:

   ```sh
   openssl req -x509 -newkey rsa:2048 -days 10000 -subj /CN=Spotters -keyout key.pem -out cert.pem
   openssl pkcs12 -export -name spotters -inkey key.pem -in cert.pem -out release.p12
   base64 -i release.p12 | pbcopy
   ```

5. In this repository's settings, under Secrets and variables > Actions, add:

   | Secret | Value |
   |---|---|
   | `APPLE_API_KEY_ID`, `APPLE_API_ISSUER` | Shown next to the Apple key |
   | `APPLE_API_KEY` | Everything in the `.p8` file |
   | `ANDROID_KEYSTORE` | What step 4 copied |
   | `ANDROID_KEYSTORE_PASSWORD` | The export password from step 4 |

   | Variable | Value |
   |---|---|
   | `SERVER_URL` | The same as `APP_URL` |
   | `APPLE_TEAM_ID` | From your Apple membership details |

Then run Actions > Release. In App Store Connect, under TestFlight, make an
external group, add the build and turn on its public link. Apple reviews the first
build. Give the server both links with `IPHONE_APP_URL` and `ANDROID_APP_URL`.

## How it works

- `app/` is the Flutter app, for phones and the web.
- `app/android/` and `app/ios/` also hold the widgets, in Kotlin and Swift. Phones
  draw widgets themselves, so they can't be made in Flutter.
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
- When someone disconnects in Hevy, the server notices within a day and deletes their
  workouts and tokens. After 7 more days it deletes the rest. If they connect again
  before that, it reads their workouts again and the streaks come back.
- The notice for users is at `<APP_URL>/privacy`. It is a draft: set `OPERATOR_NAME`
  and `CONTACT_EMAIL`, and read it through before you share the app.

## Tests

```sh
cd server && TEST_DATABASE_URL=postgresql://localhost/an_empty_database dart test
cd app && flutter test
```

On GitHub, two programs in [`server/tool/`](server/tool) also sign in, add the
widget and use it, on an Android emulator and on an iPhone simulator.

This is an independent project, not made or endorsed by Hevy. The look follows
Hevy's app, without its logo. The Figtree font is under the [SIL Open Font License](app/assets/fonts/OFL.txt).
