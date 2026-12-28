# NM Cinema for iOS (SwiftUI + AVKit)

Native iOS 16+ / iPadOS port of **NM Cinema** (the upgraded OLED Netflix-style client based on MIT-licensed `araj3539/NM-Remote`).

## Features
- **Full multi-page episode loading** (`post.php` + `episodes.php?page=2..N` up to 500 episodes — fixes the 10-episode cutoff on 25+ episode seasons like Attack on Titan S1)
- **Netflix / Prime Video / Disney+ instant switcher** across Home, Movies, and Series (with smart portrait sizing for Disney+ `/v/` posters)
- **OLED cinema UI** (`#000000` / `#E50914`, crisp white `Play` CTAs, swipeable Hero carousel, Top 10 numbered rows, Continue Watching with crimson progress bar)
- **Rich Details page**: IMDb rating badge, available audio/dub pills (`Unknown`/duplicates filtered), genres/cast/director, HTML-decoded synopses, `Episodes | More Like This` tabs, and 16:9 episode cards
- **Native `AVPlayerViewController` playback**: passes `User-Agent` and `Referer` via `AVURLAssetHTTPHeaderFieldsKey`, Picture-in-Picture, AirPlay, native audio/dub & subtitle pickers, Next Episode button, and an in-player Episodes drawer
- **Privacy & transport**: HTTPS-only (`NSAllowsArbitraryLoads = false`), zero tracking, zero ads, browsing/search send no OTP or token; watch history stays on-device in `UserDefaults`

## Build an `.ipa` via GitHub Actions
1. Open the **Actions** tab → **Build iOS IPA (Unsigned)** → **Run workflow** (also runs automatically on push to `ios/**`).
2. Download the `NM-Cinema-iOS-2.0.0-unsigned` artifact containing `NM-Cinema-iOS-2.0.0-unsigned.ipa`.
3. Sideload with **SideStore**, **AltStore**, **Sideloadly**, **LiveContainer**, or **TrollStore**.

## Build locally on a Mac (Xcode 15/16+)
```bash
python3 ios/scripts/generate_assets.py
brew install xcodegen
cd ios
xcodegen generate
open NMCinema.xcodeproj
```
