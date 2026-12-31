# Jim · your personal coach

A gym tracker that coaches you: log workouts, weights and reps, and Jim tells you what to lift next time.

**Use it:** https://jeremybaiden.github.io/jim/

## Features

- **Jim (home)**: where you are in the week, today's session with the weights to use, and Jim's notes on what to change.
- **Train**: log sets, reps, weight and reps in reserve, with a rest timer. Sessions start pre-filled with Jim's targets.
- **Friends** (More → Friends): turn it on to get a friend code, add friends with a private one-time invite code or link (instant, no accept step), and compete on a leaderboard by week, month or year (workouts, sets, volume, PRs, streak) with head to head and friend activity. Friends only see a summary; never notes, photos or body weight.
- **Build it for me** (Plan → New session): pick the session type, up to 3 muscles to target most, and a Balanced ↔ Aesthetics slider; add core work and cardio at the end. Jim picks exercises for your equipment and fits your time.
- **Cardio**: treadmill, bike, rower, elliptical, stair climber, walking, jogging and bodyweight HIIT, logged in minutes.
- **Plan**: splits for home (no equipment or dumbbells) and commercial gyms, including full body, upper/lower, PPL, Arnold, bro split and sports plans. Weekly sets per muscle against your targets.
- **Progress**: charts and history for any period (last N weeks, a date range, or hand-picked weeks), sets per muscle, strength over time and weekly volume.
- **Exercise library**: 1,300+ exercises with main muscles and subgroups (e.g. triceps medial head), multi-select filters, and your own custom exercises. 349 are courtesy of [MuscleWiki.com](https://musclewiki.com/); the rest come from the public-domain [Free Exercise DB](https://github.com/yuhonas/free-exercise-db) and Jim's own list.
- **Knows what you mean**: type any exercise name (variations, short forms like RDL, typos) and Jim works out the muscles it trains. If it can't, or gets it wrong, you pick the muscles once and Jim remembers.
- **Body weight** tracker with a 7-day average, and private **progress photos** with side-by-side compare.
- **Accounts**: sign in with Google or an emailed link to sync across devices, or use it as a guest (data stays in your browser and moves into your account when you sign in).
- **7 languages**: English, Español, Français, Português, हिन्दी, العربية (right-to-left) and 中文 (Mandarin). Picks your browser language on the first visit; change it from the 🌐 menu or Settings. Exercise names stay in English.
- **Feedback** (More → Feedback): ideas, bug reports and translation fixes, with an optional rating. Works for guests too.
- Light and dark mode, phone and desktop layouts, and a demo tour with a sample user.

## How it's built

- `index.html` is the whole app in one file (no build step needed to host it). GitHub Pages serves it from the `main` branch.
- Accounts and saving use Supabase (project `auntie-ceci`, shared with Auntie Ceci). See `supabase/README.md`.

## Credits

**Exercise information courtesy of [MuscleWiki.com](https://musclewiki.com/).** For 349 exercises (the ones that link to MuscleWiki), the names, muscles worked, subgroups, difficulty level and compound/isolation type come from MuscleWiki and remain MuscleWiki's property. Jim uses them with credit for free, non-profit use, as MuscleWiki's terms allow, and each of those exercises links back to its MuscleWiki page for demo videos and instructions. Jim does not copy MuscleWiki's videos, images, muscle-map illustrations or tools, and is not affiliated with or endorsed by MuscleWiki.

The other exercises' names, equipment and levels come from [Free Exercise DB](https://github.com/yuhonas/free-exercise-db) (public domain, Unlicense; its images are not used) or were written for Jim. Their muscles are worked out by Jim.

Charts by [Chart.js](https://www.chartjs.org/). Accounts by [Supabase](https://supabase.com/).

## Copyright

© 2026 Jeremy Baiden. All rights reserved, except MuscleWiki's exercise information, which belongs to MuscleWiki, and the public-domain Free Exercise DB data. See [LICENSE](LICENSE).
