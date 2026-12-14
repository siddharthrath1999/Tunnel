# Where Tunnel can find subtitles online

Checked on 14 December 2026, after the owner found that OpenSubtitles' API now needs a paid subscription. Prices, limits and terms change often: check the sources before relying on them.

## What Tunnel needs from a source

- A real API that the service allows apps to use. No scraping.
- Free for viewers, within the service's own rules.
- Search by IMDb or TMDB id (Tunnel already matches films to TMDB) or by file name.
- No network request unless the viewer asks for one (Tunnel's privacy rule).

## The options

| Source | What it has | Free use | Rules for apps | Fit |
| --- | --- | --- | --- | --- |
| **SubDL** | Over 6 million files in 90+ languages: films, TV and anime, including the old Subscene archive. Search by IMDb or TMDB id, or by file name | Free account and key: 2,000 searches and 50 downloads a day | Its terms (updated 6 September 2026) let an app have each viewer bring their own key, free or paid. A free key must not be shared to power a commercial service; a paid plan allows commercial apps | Best main source |
| **SubSource** | Subscene's successor: films and TV in many languages | Free key: 60 requests a minute, 7,200 a day | API docs say to keep the key private; the terms don't mention apps. Translators' credit must be kept | Good second source, with the viewer's own key |
| **Jimaku** | Mostly Japanese subtitles for anime, linked to AniList or TMDB | Free account and key; limits by IP address | One key per account; asks for a descriptive User-Agent | Optional, for anime fans who want Japanese subtitles |
| **OpenSubtitles** | The largest catalogue | Now needs a paid subscription (owner, 14 December 2026). Its help pages still mention 20 free downloads a day, but its site would not open in our browser to confirm | One login per viewer | Not now |
| **Podnapisi** | A long-running European catalogue | | | Its address did not resolve on 14 December 2026 |
| **Addic7ed** (and the Gestdown proxy) | TV subtitles | No official API. Gestdown is an unofficial proxy in front of it | | Skip |
| **Wyzie Subs** and similar | Aggregators of other sites | | They gather other sites' subtitles without those sites' API terms | Skip |

## The truly free route: the Mac itself

None of these services is open in the open-data sense. Subtitles belong to the people who wrote them, and every service has paid tiers. The only route with no account, no limits and nothing sent away is the Mac:

- Tunnel already makes subtitles from a film's speech on the Mac (Beta 2).
- Apple's Translation framework translates on the Mac for free, so a viewer could turn any subtitles (from a file, from the film, or made on the Mac) into their own language. macOS downloads each language once from Apple.
- For languages Apple lacks, Mozilla's Bergamot models (MPL-2.0) are licence-clean, as the December research report found.

## Suggestion

1. Build **Translate Subtitles on This Mac** first: free for everyone, private, no account, and it works with every film.
2. Then **Find Subtitles Online** with SubDL. Each viewer connects their own free SubDL account in Settings, as SubDL's terms allow. Tunnel keeps the key in the Keychain and goes online only when the viewer asks.
3. Add SubSource the same way, and Jimaku for anime.
4. Optionally, ask SubDL whether a free, open-source, non-commercial player can have one key for the app, so viewers wouldn't need their own account.

## Decision

The owner chose the simpler route on 14 December (decision D35): Tunnel makes subtitles on the Mac and uses no subtitle websites. One button, Make Subtitles in the viewer's language, translates the film's own subtitles when they're in another language, or listens to the film and translates what it hears. SubDL and the other sites aren't used; they can be looked at again if viewers ask. On macOS 27 this Mac's speech models listen to about 45 languages (the newer model about 24, the dictation model the rest), and its translation covers 25.

## Sources

- SubDL: [developer page](https://subdl.com/developers) and [terms](https://subdl.com/terms), read 14 December 2026
- SubSource: [API docs](https://subsource.net/api-docs) and [terms](https://subsource.net/terms), read 14 December 2026
- Jimaku: [API docs](https://jimaku.cc/api/docs), read 14 December 2026
- OpenSubtitles: [About the API](https://opensubtitles.tawk.help/article/about-the-api) and [Understanding OpenSubtitles websites and services](https://blog.opensubtitles.com/opensubtitles/web/understanding-opensubtitles-websites-and-services)
- Gestdown: [Emby forum post](https://emby.media/community/topic/117373-gestdown-addic7ed-subtitle-proxy)
- [December 2026 design and engine research](2026-12-design-and-engine-research.md): finding, timing and translating subtitles
