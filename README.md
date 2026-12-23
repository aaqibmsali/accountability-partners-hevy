# Accountability Partners for Hevy

A workout streak you keep with a friend, built from the workouts you both log in Hevy. You both hit your weekly goal, it grows. One of you doesn't, it ends. It's about showing up for each other, so there are no ranks or scores. Made for the Utility category of [Hevy Labs](https://www.hevyapp.com/labs/).

**Status:** the widget and its streaks work with sample data. Connecting Hevy accounts, live updates, nudges, photo sharing and invite links are not built yet.

## Run it

Needs Node 22.18 or later.

```bash
npm install
npm run dev
npm test
```

Add `?widget=small`, `?widget=medium` or `?widget=large` to the address to show one widget on its own.

## How streaks work

- **Goal:** each person picks how many days a week they train. Two workouts in one day count as one day.
- **Shared streak:** the weeks in a row you both hit your own goals, since you became partners. It's weekly so rest days never break it.
- **This week:** adds to the streak as soon as you're both done. Weeks start on Monday in each person's own time zone.
- **Hourglass:** one of you has no rest days left, so they must train every remaining day.
- **Ended:** one of you can no longer reach the goal this week.
- Only the days someone trained are used, never what they lifted.
- **Instant photo:** after a workout you can add one photo. Partners see it for 24 hours. It's optional and never affects a streak. Photos are cropped and redrawn in the browser, which drops location data. In this preview they never leave the device.

## Where things are

- `src/lib/streaks.ts`: weeks and shared streaks, from workouts in the shape of Hevy's `GET /v1/workouts`
- `src/lib/demo.ts`: the sample group
- `src/Widget.tsx`: the widget in three sizes
- `src/SmallWidget.tsx`: the square widget and its rolling faces
- `src/Together.tsx`: one shared streak up close
- `src/Snap.tsx`, `src/Print.tsx` and `src/lib/photos.ts`: taking and showing the instant photo
- `public/photos/`: sample photos, rendered in Blender for this project
- `src/Phone.tsx`: mock iPhone and Android home screens for the preview
