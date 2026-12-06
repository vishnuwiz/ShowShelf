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
- Profile keeps its inline Settings card (theme, haptics) and adds an "All settings" row that opens `SettingsScreen` (`lib/screens/settings.dart`).
- Settings is grouped rows on one card per group: Profile (edit), Account (`AccountSection`, unchanged), Look and feel (Appearance & motion), Data (Data & sync). Sub-screens push on the current tab, so the nav bar stays.
- Appearance & motion reads and writes the same `AppState` values as Profile (`setDark`, `setHaptics`) and shows the device's reduced-motion setting read-only; Data & sync shows `AppState.hasUnsaved` and calls `flush()` on "Sync now".
- Icon tiles are neutral: lime stays on the primary action, progress and the active tab.
