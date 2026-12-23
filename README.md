# Ikeru 生ける

A Japanese learning app for French and English speakers, on iPhone, with an
Apple Watch app, complications, widgets and a Live Activity.

*Ikeru* means "to keep alive". Your Japanese is a garden: what you know is
printed crisp, what you forget crumbles grain by grain, and a session inks it
again. The app takes a beginner from their first hiragana to the **JLPT N5**
perimeter — and stops there, deliberately. It is not a path to fluency, and it
doesn't claim to be one.

[![TestFlight](https://img.shields.io/badge/TestFlight-public%20beta-blue)](https://testflight.apple.com/join/kC7FfYxW)
&nbsp; Web page: <https://nicolasbataille.github.io/Ikeru/>

<p>
  <img src="docs/assets/phone-en.png" width="240" alt="The home screen: a lake, a blossoming tree, and 18 characters that are fading.">
  <img src="docs/assets/write-en.png" width="240" alt="Writing the character 山, stroke by stroke.">
  <img src="docs/assets/mistake-en.png" width="240" alt="A sentence put back in the right order, with the explanation.">
</p>

---

## What it does

- **A first lesson instead of a tour**: hear あ, trace it, recognise it, and the
  first blossom of the garden opens. About a minute, no account.
- **Memory you can see.** Ink strength is the recall probability given by
  **FSRS-5**, computed on the phone. A slider shows what would be left in a
  week, a month or three. One deliberate deviation from FSRS, documented in
  `FSRSService`: due dates land at least a day out, and same-day relearning is
  the session layer's job.
- **Six kinds of exercise** — recall, grammar, handwriting, sentence building,
  listening, speaking — that say *why* an answer was wrong: the reading of the
  word you picked, the stroke drawn backwards, the rule of the particle.
- **Ten encounters with Sakura**, written in advance and played offline: no key,
  no network. Free conversation with an AI also exists, with the learner's own
  key and after an explicit consent screen.
- **A notebook for the AI you already use**: the app writes a request with the
  words you know; the answer you paste back is checked line by line and becomes
  a new encounter. The app contacts nobody.
- **Your own texts**, pasted or photographed: cut into words, readings on
  demand, unknown words one tap away from your cards.
- **On the wrist**: a thirty-second quiz, and the pitch accent of words played
  as taps.
- **Local-first storage**, with an optional cloud backup, off by default.

### The dithering

Every picture is drawn by the code, pixel by pixel, in `IkeruCore/Sources/Grain`:
the lake follows the learner's hour and season, a blossom opens for each
character known, and the same grain dissolves the ink of what is being
forgotten. It never carries text that has to be read at small size, holds still
with *Reduce Motion* and in Low Power Mode, and stops when nobody is looking.

### Honest scope

The shipped content bundle is, exactly:

| | |
|---|---:|
| kanji | 91 |
| radicals | 79 |
| kana | 142 |
| vocabulary | 693 |
| grammar points | 51 |
| example sentences | 632 |
| encounters | 10 |
| bundled audio clips | 1739 |

Of those sentences, 96 are Ikeru's own and 536 come from Tatoeba. Of the
vocabulary, 205 words are Ikeru's own list and 488 come from the Tanos JLPT N5
list — but every English and French meaning is written for Ikeru, including for
the imported words. The split is recorded per row (`vocabulary.list_source`), so
that claim is a query rather than a promise.

The bundled audio covers what the lessons speak: all 208 drillable kana, all 665
distinct vocabulary readings, all 632 example sentences. Two things still use
the voice of the phone: the lines of the encounters, and the second and third
examples of a grammar point. `python3 scripts/generate-audio.py --missing` lists
them.

That is JLPT N5 and no further. N4 and beyond are not in the app, and the
onboarding copy says so.

Known gaps — what is untested, unverified, or knowingly deferred — are tracked
in a register kept outside this repository, one entry per gap, with severity and
what would close it. It is kept deliberately unflattering.

---

## Architecture

```
Ikeru/          iOS app target — SwiftUI views, view models
IkeruCore/      Swift package — models, services, repositories, theme
IkeruWatch/     watchOS companion, embedded in the iPhone app
IkeruWatchWidget/  complications, embedded in the watch app
IkeruWidget/    home-screen, lock-screen and Live Activity extension
Shared/         views and payloads compiled into several of these targets
IkeruTests/     app-target tests
scripts/        content pipeline, lint, store pictures (StoreShots)
docs/           the web page and the privacy policy
```

**IkeruCore** holds everything that isn't a view, so it can be tested without a
simulator: the FSRS scheduler, the session planner, the sync engine, the AI
provider chain, the content repositories.

- **Swift 6**, strict concurrency. Actors for shared mutable state, `Sendable`
  value types across isolation boundaries.
- **SwiftData** with a versioned schema (currently V6) and tested migrations.
- **iOS 17+**, watchOS 10+, arm64, iPhone only.

### Cloud sync

Optional, off by default, and **local-first** — the app is fully functional with
it disabled. Backed by Supabase (EU region) with an **anonymous identity**: no
account, no email, a token in the device Keychain.

Every row carries `user_id` and every table has row-level security comparing it
to `auth.uid()` from the caller's own verified JWT, so the publishable key
embedded in the binary grants nothing on its own. Merge is last-writer-wins per
field with FSRS history replay, and deletions propagate as tombstones.

Schema and policies live in [`supabase/migrations/`](supabase/migrations/).

---

## Build

No secrets are needed to build or test.

```bash
# iOS app (no signing)
xcodebuild build -project Ikeru.xcodeproj -scheme Ikeru \
  -destination "generic/platform=iOS" \
  -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO

# Core package tests
cd IkeruCore && swift test --no-parallel
```

Schemes: `Ikeru`, `IkeruWatch`, `IkeruWidget`.

Two traps worth knowing before you run the tests:

- **`--no-parallel` is required** for the SwiftData suites.
- **`LegacyStoreMigrationTests` must run in its own process.** Opening a
  container with the frozen V1 snapshots poisons CoreData's process-global
  entity↔class cache for `RPGState`; every later V2 fetch in that process can
  materialise the wrong class. Neither `.serialized` nor `--no-parallel` is
  enough — the poisoning outlives the suite.

  ```bash
  cd IkeruCore && swift test --no-parallel --filter "LegacyStoreMigration"
  ```

Branch flow is two-stage: feature branches open a PR against `dev`, which CI
validates without deploying; `master` is release-only, and every push to it
spends a TestFlight build.

The wider conventions, the engineering log and the gap register are working
documents kept outside this repository — they are notes to ourselves, not part
of the app.

---

## Content and licences

| Source | Licence | Used for |
|---|---|---|
| [KanjiVG](https://kanjivg.tagaini.net/) — Ulrich Apel | CC BY-SA 3.0 | stroke-order vector paths |
| [KANJIDIC](https://www.edrdg.org/) — EDRDG | CC BY-SA 4.0 | kanji readings and meanings |
| [Tatoeba](https://tatoeba.org/) contributors | CC BY 2.0 FR | example sentences |
| [VOICEVOX](https://voicevox.hiroshiba.jp/) — 四国めたん | VOICEVOX terms | bundled pronunciation audio |
| Noto Serif JP — Google Fonts | SIL OFL 1.1 | Japanese typeface |

Vocabulary, grammar notes and radical decompositions are written for Ikeru.

Provenance here is measured, not assumed. The kanji readings were once
documented as hand-authored; a diff against KANJIDIC showed all 63 dotted kun
readings byte-identical to its okurigana convention and the on-readings
reproducing its ordering in 89 of 90 kanji, so KANJIDIC is credited. The same
diff is why **RADKFILE is not** credited — only 36 of 90 radical decompositions
match it. Crediting a source you didn't use is the same error with the sign
flipped.

Per-row provenance for sentences is stored in the content bundle, so imported
and original sets stay distinguishable.

---

## Privacy

No analytics, no tracking, no ad SDKs. Learning data stays on the device unless
cloud backup is explicitly enabled. Account deletion removes every server row
via `ON DELETE CASCADE` from the auth user.

Full policy: <https://nicolasbataille.github.io/Ikeru/privacy.html>

---

## Status

Public beta on TestFlight, not yet on the App Store. The repository is public as
a portfolio — it is a real app under active development, not a finished
artefact, and there is a register of where it isn't done, kept honestly and kept
out of this repo.
