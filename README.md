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

## Web app

The same code runs in the browser and is hosted inside the ShowShelf website at `/app/`.

1. In the Firebase console open Project settings, then Your apps, and add a **Web** app. Copy its `appId` into `tmdb.json` as `FIREBASE_WEB_APP_ID`.
2. In Authentication, then Settings, then Authorized domains, add the website's domain (for example `showshelfapp.netlify.app`). Google sign-in uses a pop-up on the web, so the domain must be listed.
3. Build and copy it into the website repo (next to this one, or pass `-Site`):

```powershell
.\tool\build_web.ps1
```

Then commit and push the website repo. To try it locally: `flutter run -d chrome --dart-define-from-file=tmdb.json`.

The layout follows the window (`Bp` in `lib/ui/web_frame.dart`): under 900 px it is the phone layout with the bottom tab bar; from 900 px a sidebar replaces it (icons only until 1200 px), Home becomes two columns and Ctrl K opens search. The sign-in and profile-setup pages stay in a phone-sized column. A TMDB key built into a web app is visible to anyone who opens the page, so use one you can rotate. CI also builds the web app, so a change that breaks it is caught before it ships.

## Release APK

The release workflow (`.github/workflows/release-apk.yml`) builds a signed release APK on GitHub and attaches it to a release, so nothing is built on your laptop. Run it from the Actions tab (Release APK, Run workflow) or push a tag such as `v1.0.0`.

One-time setup:

1. Make a signing key and keep it safe. If you lose it, you can never publish an update that installs over the old one. `keytool -genkeypair -v -keystore showshelf-release.jks -alias showshelf -keyalg RSA -keysize 2048 -validity 10000`
2. Add these repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_BASE64` (the key file as base64, in PowerShell `[Convert]::ToBase64String([IO.File]::ReadAllBytes("showshelf-release.jks")) | Set-Clipboard`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, and `TMDB_JSON` (the whole contents of your `tmdb.json`).
3. Add the key's SHA-1 and SHA-256 to the Android app in the Firebase console (Project settings, Your apps, Add fingerprint), then replace `android/app/google-services.json` with the downloaded copy. Without this, Google sign-in fails in the release APK. `keytool -list -v -keystore showshelf-release.jks -alias showshelf` prints both.

A laptop build with `flutter build apk --release` still uses the debug key, as before. An APK signed with a different key will not install over one signed with another: uninstall first.

## Region and location

Home and Discover show **In cinemas in {country}**, **Popular on streaming in {country}** and, for some countries, **Popular in {language}**, all from TMDB. Where to watch uses the same country. The country comes from, in this order: a country chosen in Settings, then Region; the last location result, only while "Use my location" is on; the device language; then US (`lib/region.dart`).

- Location is opt-in. It is requested only when you turn on "Use my location" or tap "Improve suggestions", after a one-line explanation. One low-accuracy reading, no background or continuous tracking. Android asks for `ACCESS_COARSE_LOCATION` only; iOS has `NSLocationWhenInUseUsageDescription`; the web uses the browser prompt.
- The coordinates are sent once to [BigDataCloud's free client-side reverse-geocoding endpoint](https://www.bigdatacloud.com/free-api/free-reverse-geocode-to-city-api) (no key; its fair-use policy asks for calls made from the device with its current position) to find the country and state. Only the country and state are kept and synced with the library. Coordinates are never stored. Turning "Use my location" off deletes them. TMDB is only sent the country code.
- Limits: TMDB has no city or cinema data, so location only improves the country and the language row. There are no nearby cinemas or showtimes; those would need a separate paid data service.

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
