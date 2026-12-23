# Accountability Partners for Hevy

A widget with a weekly leaderboard and streaks for you and the friends you invite, built from the workouts you log in Hevy. Made for the Utility category of [Hevy Labs](https://www.hevyapp.com/labs/).

**Status:** the widget and its scoring work with sample data. Connecting Hevy accounts, live updates and invite links are not built yet.

## Run it

Needs Node 22.18 or later.

```bash
npm install
npm run dev
npm test
```

Add `?widget=small`, `?widget=medium` or `?widget=large` to the address to show one widget on its own.

## How scoring works

- **Goal:** each person picks how many days a week they train.
- **Streak:** weeks in a row that goal was hit. An unfinished week never breaks a streak, and it counts as soon as the goal is hit.
- **Streak at risk:** the goal is only reachable by training every day left this week.
- **Leaderboard:** ranked by days trained, volume or time, from Monday in each person's own time zone. Two workouts in one day count as one day. Ties go to whoever trained longer.
- **Head to head:** three rounds (days, time, volume) this week or over the last 30 days. A level round goes to nobody.
- **Volume:** weight × reps, without warm-up sets.

## Where things are

- `src/lib/scoring.ts`: standings and streaks, from workouts in the shape of Hevy's `GET /v1/workouts`
- `src/lib/demo.ts`: the sample group
- `src/Widget.tsx`: the widget in three sizes
- `src/Compare.tsx` and `src/lib/compare.ts`: the head-to-head match between you and a friend
- `src/SmallWidget.tsx`: the square widget and its rolling faces
- `src/Phone.tsx`: mock iPhone and Android home screens for the preview
