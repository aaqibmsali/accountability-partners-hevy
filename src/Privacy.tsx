const REPO = 'https://github.com/aaqibmsali/accountability-partners-hevy'

export function Privacy() {
  return <main className="page text">
    <h1>Privacy</h1>
    <p>Accountability Partners is an independent companion to Hevy. Hevy doesn't run or endorse it.</p>
    <h2>What we get from Hevy</h2>
    <p>With your permission we can read your workouts, your username and your profile picture. We can't change anything in your Hevy account.</p>
    <h2>What we keep</h2>
    <ul>
      <li>The day of each workout. Never your exercises, weights or notes.</li>
      <li>Your username, a link to your profile picture, your time zone and your weekly goal.</li>
      <li>If you turn on photos, a link to your latest workout photo for 24 hours.</li>
      <li>Who your partners are, and the keys that let us read from Hevy, which are encrypted.</li>
    </ul>
    <h2>Who sees it</h2>
    <p>Only the partners you accept. They see your username, picture, weekly goal, the days you trained and, if you turn it on, your photo. We never sell your data, use it for ads or train AI with it.</p>
    <p>The app and its database run on Cloudflare.</p>
    <h2>How to stop</h2>
    <ul>
      <li>Stop sharing with one friend: open them and choose Remove partner.</li>
      <li>Delete everything: open Settings and choose Delete my data. It's removed straight away.</li>
      <li>Disconnect in Hevy, under Apps and AI plugins. We delete your workouts and picture the next time we check, and the rest a week later in case you reconnect.</li>
    </ul>
    <p>You need to be 16 or older. Questions? <a href={`${REPO}/issues`}>Ask on GitHub</a>, but don't post private details there.</p>
    <p><a href="/">Back to the app</a></p>
  </main>
}
