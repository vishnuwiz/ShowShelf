# ShowShelf

Your stories. Your collection. A movie, TV and anime tracker built in Flutter from the ShowShelf design prototype.

## Run

```sh
flutter pub get
flutter run            # Android, iOS or web
flutter test           # widget tests for the main flows
```

Requires Flutter 3.50+ (Material comes from the `material_ui` package).

## What is in it

Eight screens, all wired to one shared state:

| Screen | Interactions |
|---|---|
| Home | Continue watching card with **Mark as watched** (success state, then advances to the next episode), series progress ring, Up next with reminder toggles, library counters that count up and open the filtered Library, Recently watched. Skeleton on first load. |
| Discover | All / Movies / Series / Anime filters, trending, popular rows, top rated, genre tiles that open Search. |
| Movie details | Parallax backdrop, watchlist toggle with toast, watch status segmented control, 5-star rating, cast, similar titles. |
| Series details | Progress bar, season chips, per-episode watched toggles, **Mark season watched**, "Season N complete" pill with one expanding ring. |
| Library | Status tabs, in-library search, sort cycle (Recent, A to Z, Rating), grid/list view, animated empty shelf. |
| Calendar | Month navigation (Monday start), release dots, today ring, day list with reminder switches, empty day state. |
| Profile | Count-up stats, tappable monthly chart, year and genre bars, actors, recently completed, dark/light switch, new-user preview toggle. |
| Search | Recent searches (remove, clear all), trending searches, suggestions, results grouped Movies / TV shows / People, no-results state. |

Motion stays within 200 to 400 ms with spring easing on presses, toggles and the nav indicator. Every animation collapses to instant when the OS asks for reduced motion.

## Layout

```
lib/
  main.dart        app + theme switching
  theme.dart       colour tokens (dark, light), text helper, motion curves
  data.dart        demo catalogue, releases, episode helpers
  state.dart       AppState (ChangeNotifier) + AppScope
  shell.dart       bottom nav, per-tab navigator, toast and season overlays
  ui/art.dart      generated poster artwork (CustomPainter)
  ui/kit.dart      icons, buttons, chips, switch, segmented control, bars, entrance animations
  screens/         one file per screen (movie and series share details.dart)
```

## Notes

- The catalogue in `lib/data.dart` is real: movies, series and anime with their real years, runtimes, cast and creators. Ratings are approximate TMDB-style averages, and the synopses are written for ShowShelf. Only Severance has real episode titles; other series show "Episode N".
- Posters are painted in code by default (gradient, light source, silhouette, title type). With a TMDB key the app fetches each title's real poster in the background (`lib/tmdb.dart`); the painted poster shows while loading or if anything fails.
- The release calendar and the Profile stats are demo placeholders, pinned to 20 November 2026. They are not real schedules or viewing history. Changes reset on restart.
- Fonts (Inter, Poppins, Bebas Neue, Fraunces ExtraBold) are bundled under `assets/fonts` with their OFL licences.

## TMDB posters
1. Create a free account at https://www.themoviedb.org, then go to Settings, then API, and copy your API key.
2. Copy `tmdb.example.json` to `tmdb.json` and paste the key in. `tmdb.json` is git-ignored, so it is never committed.
3. In VS Code choose the "ShowShelf (with TMDB posters)" run configuration, or run `flutter run --dart-define-from-file=tmdb.json`.

For release builds pass the same `--dart-define`. A key compiled into an app can be extracted, so use a key you are happy to rotate. Without a key the app makes no TMDB requests. TMDB's terms require the attribution line shown at the bottom of the Profile screen.

With a key, TMDB also supplies each series' real episode names, runtimes, descriptions and stills, plus wide backdrop images on the details screen and Home card. If the app shows painted art and "Episode 1, Episode 2" style names, it was started without the key: look in the VS Code Debug Console for a line starting "TMDB:" (it says "no TMDB_API_KEY" when the key is missing, or the HTTP status when TMDB rejects it).

## Data

There is no sample data in the app. Everything comes from two places:

- **Firestore**: each signed-in person has one document, `users/{uid}`. It holds their `profile`
  (username, display name, avatar) and their library (status, ratings, watched episodes, saved titles,
  activity). The existing rules already limit it to its owner.
- **TMDB**: movies, series, posters, cast, episodes and release dates (see "Real movies and series").

A new person is asked to create a profile first. Every screen has a loading skeleton and an empty state.
Without a TMDB key, Discover and Search say so instead of showing placeholder titles.
