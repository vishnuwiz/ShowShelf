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
- Posters are painted in code by default (gradient, light source, silhouette, title type). To show real artwork, set `poster:` on a `Show` to an image URL, for example a TMDB image URL (`https://image.tmdb.org/t/p/w500/<poster_path>`) using your own TMDB key. If the image cannot load, the painted poster shows instead. TMDB asks for attribution when you use its images.
- The release calendar and the Profile stats are demo placeholders, pinned to 20 November 2026. They are not real schedules or viewing history. Changes reset on restart.
- Fonts (Inter, Poppins, Bebas Neue, Fraunces ExtraBold) are bundled under `assets/fonts` with their OFL licences.
