# Accountability Partners for Hevy

A workout streak you keep with a friend, built from the workouts you both log in Hevy. You both hit your weekly goal, it grows. One of you doesn't, it ends. It's about showing up for each other, so there are no ranks or scores. Made for the Utility category of [Hevy Labs](https://www.hevyapp.com/labs/).

**Status:** the app, Hevy login, invites and live updates are built and tested against a stand-in that follows [Hevy's docs](https://developers.hevy.com). It hasn't been connected to real Hevy accounts yet.

An independent companion to Hevy, not made or endorsed by Hevy.

## Put it online

You need a free [Cloudflare](https://dash.cloudflare.com) account and a Hevy account.

1. **Cloudflare:** go to Workers & Pages, create an application and import this repository. Set the build command to `npm run build` and the deploy command to `npx wrangler deploy`. The database is created for you. Copy the address you get, such as `https://accountability-partners.NAME.workers.dev`.
2. **Hevy:** create an app at [developers.hevy.com/apps](https://developers.hevy.com/apps) with
   - redirect URI: your address followed by `/auth/callback`
   - webhook URL: your address followed by `/hevy-webhook`
   - scope: `read-workout` only
3. **Cloudflare again:** in the app's settings, under Variables and Secrets, add `HEVY_CLIENT_ID` and `HEVY_CLIENT_SECRET` as secrets. Never put them in this repository.

Hevy lets 10 accounts use it straight away. Opening it to everyone needs their approval, and so does showing one person's data to another.

## Run it on your computer

Needs Node 22.18 or later.

```bash
npm install
npm run demo
npm test
```

`npm run demo` shows the widget with sample data. `npm run dev` runs the real app: copy `.dev.vars.example` to `.dev.vars` first and fill it in. `npm test` runs the whole app against the stand-in Hevy.

In the demo, add `?widget=small`, `?widget=medium` or `?widget=large` to show one widget on its own.

## How the Hevy connection works

- **Login:** people log in with Hevy and allow read-only access to their workouts. Tokens stay on the server, encrypted.
- **New workouts:** Hevy messages `/hevy-webhook` when someone saves one. Every message's signature is checked.
- **Edits, deletions and missed messages:** picked up when someone opens the app, and about once an hour.
- **What's kept:** the day of each workout, and a link to its photo for 24 hours if they share photos. Never exercises or weights.
- **Disconnecting:** deletes the workouts and pauses the streak. Everything else goes after 7 days unless they log in again.

## How streaks work

- **Goal:** each person picks how many days a week they train. Two workouts in one day count as one day.
- **Shared streak:** the weeks in a row you both hit your own goals, since you became partners. It's weekly so rest days never break it.
- **This week:** adds to the streak as soon as you're both done. Weeks start on Monday in each person's own time zone.
- **Hourglass:** one of you has no rest days left, so they must train every remaining day.
- **Ended:** one of you can no longer reach the goal this week.
- Only the days someone trained are used, never what they lifted.
- **Instant photo:** the first photo on a workout in Hevy. Partners see it for 24 hours, if you've turned that on. It never affects a streak. The demo has its own camera button, and those photos never leave the device.

## Where things are

- `worker/`: the server: login, invites, webhook and sync
- `test/`: the stand-in Hevy and the tests that use it
- `src/Live.tsx`: the real app
- `src/Demo.tsx`: the sample data demo, at `/demo`
- `src/lib/streaks.ts`: weeks and shared streaks
- `src/lib/demo.ts`: the sample group
- `src/Widget.tsx`: the widget in three sizes
- `src/SmallWidget.tsx`: the square widget and its rolling faces
- `src/Grew.tsx`: the moment a streak grows, shown once on each device
- `src/Together.tsx`: one shared streak up close
- `src/Snap.tsx`, `src/Print.tsx` and `src/lib/photos.ts`: the instant photo
- `public/photos/`: sample photos, rendered in Blender for this project
- `src/Phone.tsx`: mock iPhone and Android home screens for the preview
