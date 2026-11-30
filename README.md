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

After sign-in, a first-time user creates a profile (display name, unique username, avatar from a grid). Then eight screens, all wired to one shared state:

| Screen | Interactions |
|---|---|
| Home | Continue watching card for your most recent in-progress series with **Mark as watched** (success state, then advances to the next episode), series progress ring, Up next from TMDB's next-episode dates with reminder toggles, library counters that open the filtered Library, Recently watched. Skeletons while the library loads, empty states for a new shelf. |
| Discover | All / Movies / Series / Anime filters over TMDB trending, popular and top-rated lists, genre tiles that open Search. Skeleton rows while loading, per-list retry. |
| Movie details | Parallax backdrop, watchlist toggle with toast, watch status segmented control, 5-star rating, cast, similar titles. |
| Series details | Progress bar, season chips, per-episode watched toggles, **Mark season watched**, "Season N complete" pill with one expanding ring. |
| Library | Status tabs, in-library search, sort cycle (Recent, A to Z, Rating), grid/list view, animated empty shelf. |
| Calendar | Month navigation (Monday start) from the current month, dots for the next episode or release date TMDB lists for titles on your shelf, today ring, day list with reminder switches, empty day state. |
| Profile | Avatar, display name, @username and join date with Edit. Stats worked out from your shelf (movies, series completed, episodes, watch time), favourite genres, most-watched actors, recently completed. Empty state for a new shelf, account and dark/light switch. |
| Search | Recent searches (remove, clear all), TMDB's trending titles as quick searches, suggestions, results grouped Movies / TV shows / People, no-results state. |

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

- There is no built-in or sample content. Every title, poster, episode and release date comes from TMDB (`lib/tmdb.dart`); without a TMDB key the catalogue screens say it is not connected.
- Each person's library is one Firestore document, `users/{uid}`. Their profile is `profiles/{uid}`, and each username is claimed by `usernames/{username}` in the same transaction, so usernames stay unique. Deploy `firestore.rules` after changing it: `firebase deploy --only firestore:rules`.
- Avatars are original faces painted in code (`lib/ui/avatars.dart`). Posters fall back to painted art when TMDB has no image.
- Fonts (Inter, Poppins, Bebas Neue, Fraunces ExtraBold) are bundled under `assets/fonts` with their OFL licences.

## TMDB posters
1. Create a free account at https://www.themoviedb.org, then go to Settings, then API, and copy your API key.
2. Copy `tmdb.example.json` to `tmdb.json` and paste the key in. `tmdb.json` is git-ignored, so it is never committed.
3. In VS Code choose the "ShowShelf (with TMDB posters)" run configuration, or run `flutter run --dart-define-from-file=tmdb.json`.

For release builds pass the same `--dart-define`. A key compiled into an app can be extracted, so use a key you are happy to rotate. Without a key the app makes no TMDB requests. TMDB's terms require the attribution line shown at the bottom of the Profile screen.

With a key, TMDB also supplies each series' real episode names, runtimes, descriptions and stills, plus wide backdrop images on the details screen and Home card. If the app shows painted art and "Episode 1, Episode 2" style names, it was started without the key: look in the VS Code Debug Console for a line starting "TMDB:" (it says "no TMDB_API_KEY" when the key is missing, or the HTTP status when TMDB rejects it).
