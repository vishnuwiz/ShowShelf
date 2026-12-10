# ShowShelf design: cinematic minimalism

- Surfaces: bg #101114, bg2 #181A1F, card #202329 with a 7% white hairline. One accent, lime #C6FF4D, kept for the primary action, progress and the active tab.
- Type: Poppins for display (`hd()` in `lib/theme.dart`), Inter for everything else.
- Shape tokens (`lib/theme.dart`): `kRCard` 20, `kRHero` 28, `kRChip` 22, `kRPoster` 16. Icon buttons are circles; chips, buttons and the search field are pills.
- Targets: every control keeps a 44px touch area (chips are drawn 38px tall inside it). Text secondary #9AA0AB on #101114 is above 4.5:1.
- Navigation: five tabs, active tab shows a lime-tinted pill behind the icon and a bold 11px label.
- Motion: unchanged tokens (`kEase`, `kSpring`), all routed through `ms()` so reduced motion still collapses them to zero.
- Behaviour, data, sync and routing are untouched: this is a styling pass over the shared kit, the nav bar and the Home header.

## Screens
- Every main screen starts with `BrandHeader` (mark, wordmark, round actions) and a Poppins title.
- Posters show their score as a dark chip, top left. Discover: segmented All/Movies/Series/Anime, genre chips that open search, trending rails with large lime rank numerals.

## Settings
- Profile is a hero card (avatar, name, handle, joined, Edit, Settings button), one card with the four base numbers, a Watch stats card, Recently completed, and one Settings row that opens `SettingsScreen` (`lib/screens/settings.dart`). It has no charts: genre split, hours per month, streaks and most-watched actors are on the Stats screen (`lib/screens/stats.dart`). Theme, haptics and sign out are reached through Settings.
- Settings is grouped rows on one card per group: Profile (edit), Account (`AccountSection`, unchanged), Look and feel (Appearance & motion), Data (Data & sync). Sub-screens push on the current tab, so the nav bar stays.
- Appearance & motion reads and writes `AppState` values (`setDark`, `setHaptics`) and shows the device's reduced-motion setting read-only; Data & sync shows `AppState.hasUnsaved` and calls `flush()` on "Sync now".
- Region (Look and feel) is a row with the country and its source as the value; its screen has the "Use my location" switch, "Use device setting", a searchable country list and the privacy note. Suggestion rows on Home and Discover (`lib/screens/suggestions.dart`) use `HRow` and `PosterCard`, show a caption of what they are based on, and offer "Improve suggestions" while only the device language is known.
- Icon tiles are neutral: lime stays on the primary action, progress and the active tab.

## Wide windows (web)
- Breakpoints (`Bp`, `lib/ui/web_frame.dart`): under 900 px the phone layout; 900-1199 px a sidebar as an 84px icon rail; 1200 px and up a 248px sidebar with labels, search, shelf counts and the theme switch. Content is capped at 1240px and centred.
- The sidebar is the same five tabs as the bottom bar, with the same lime-tinted active pill. Ctrl K / Cmd K opens search.
- Home is two columns from 900 px: continue watching and picks on the left, up next and library counts on the right.
- Sign-in, profile setup and the loading and error pages keep the phone-sized column (`WebFrame`).
