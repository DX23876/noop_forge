# Package D: documentation layout (proposal)

Status: proposal only. Nothing was moved, renamed or edited; this file is the only output. Written 2026-12-08
against `main` at `e808f5b`. Compared with `/home/user/ryanbr/noop` (shallow upstream clone).

## 0. How to read the numbers

- **Scope inventoried:** 197 Markdown files: root (11), `docs/` (all, incl. `releases/` 39 and `superpowers/` 28),
  `docs/fork/` with subfolders (73), `android/README.md`. Out of scope (not docs layout): `Packages/*/README.md`,
  `Tools/*/README.md`, `Tools/PARITY_GOVERNANCE.md`, `Vendor/`, `.github/` templates, DocC files. There are no other
  Markdown files under `android/` apart from `README.md`.
- **Last commit date:** nearly every file reads `2026-12-06`. The local history was squashed or rewritten (141
  commits in total), so `git log -1 --format=%cs` is useless for ageing a doc. Only four files carry a different
  date (all 2026-12-07): `docs/FORK_GUIDE.md`, `docs/fork/STATE.md`, `docs/fork/decisions.md`,
  `docs/fork/releases/v13.1.0.md`. The column is therefore omitted from the group tables below and stated once; per-file dates are in
  the scratch inventory, and the age signal comes from each file's own "Stand"/"Decided" line instead.
- **Origin:** "upstream" = the same path exists in `/home/user/ryanbr/noop`. **"upstream*" = exists upstream and the
  fork has edited it** (`cmp` differs), so merges touch it. "fork" = path absent upstream.
- Upstream files stay where they are (merge cost). Every move below concerns fork-only files only.

## 1. Findings that matter most

1. **`AGENTS.md` is knowingly stale for Android and parity** (upstream*, kept verbatim by decision). Statements that no
   longer match: "Android is an independent Kotlin/Compose/Room reimplementation" (lines 46-50, 262-263); "The
   cross-platform parity contract (the #1 rule)" with Kotlin twins, byte-identical oracles and the `.noopbak`
   whitelist (retired 2026-07-23); "Room (Android) and GRDB (iOS) migrations must agree" (84-85); "Android is a full
   shipped app / macOS is the reference" (Architecture paragraph); the CI table says `app-build.yml` has no push
   trigger and is "active" while `AGENT_RULES.md` says it is not dispatched routinely. `AGENT_RULES.md` already
   overrides all of it and `CLAUDE.md` tells the reader so. Verdict: **leave in place, do not edit** (upstream's
   guide "kept verbatim"); make the override loud with one line at the top of `docs/README.md` and in the reading
   order (section 4). The fork banner line 2 of `AGENTS.md` already says "overrides this file where they conflict".
2. **Same staleness, less announced, in other upstream* docs:** `docs/CONTRIBUTING.md` (twin x7, parity contract),
   `docs/ANALYTICS.md` (twin x7), `docs/DATA_MODEL.md` (Room x3), `docs/BUILD.md` and `CONTRIBUTING.md` (Room),
   `docs/ARCHITECTURE.md` (Room), `docs/FAQ.md` (parity contract), `docs/LIBRARY.md` (twin x2),
   `android/README.md` (Room x8, but opens with a fork banner that corrects it). Each needs either a banner at the
   top (small, merge-friendly: one inserted blockquote like the one in `android/README.md`) or a section-level fix
   in a docs round. Not done here.
3. **The `docs/README.md` "Documentation map" and the "Documentation map" in `docs/FORK_GUIDE.md` (lines 272-321)
   are two indexes of the same files.** FORK_GUIDE's fork table is older (misses `COACH`-adjacent files, `STATE.md`,
   `COPY_GUIDE.md`, `AGELESS.md`, `releases/`-split, `code-health`, `agent-runs`). AGENT_RULES.md says "Everything
   else that is true here ... is in FORK_GUIDE.md". Recommendation: one index only, `docs/README.md`;
   FORK_GUIDE keeps a one-line pointer.
4. **`decisions.md` points at `CLAUDE.md § Documentation & session workflow`**, which no longer exists there
   (`CLAUDE.md` is 6 lines; that section is in `docs/FORK_GUIDE.md`). Text reference, not a link, so the link check
   does not catch it.
5. **Language mix:** the fork writes English for repo text, yet these fork docs are German: `APPLE_WORKOUT_HR_PLAN`,
   `SETTINGS_REDESIGN_PLAN` (says itself "Vor einem Commit ins Englische übertragen"), `TRAINING_LOAD_PLAN`,
   `cardio-i18n`, `momentum-i18n`, `plans-i18n`, `redesign-briefing`, `redesign-prompts`, `design/design-spec`,
   `feature-spec`, `code-health/*`, `android/PARITY-PLAN`. Archive them as is; do not translate finished plans.
6. **Hard-coded doc paths in code and CI** (any move must update these in the same commit, and the gates run):
   - `docs/fork/android/screen-map.json` (`Tools/check_platform_parity.py:43`, `test_check_platform_parity.py`,
     `test_android_ios_parity.py`, `.githooks/commit-msg` via the tool). **Do not move.**
   - `docs/fork/releases/v<VERSION>.md` (`publish-ios-release.yml:70`, `Tools/appchangelog-gen.py`,
     `Tools/build_app_feed.py`, tests). **Do not move.**
   - `docs/fork/code-health/` (`Tools/code_health.py`, `test_code_health.py`): fixed output location. Keep.
   - `docs/fork/food-data/` (`food-packs.yml` comment, attribution), `docs/fork/decisions.md`,
     `docs/fork/AGENT_RULES.md`, `docs/fork/STATE.md`, `docs/fork/android/{PLAN,CORE-ONLY-PLAN,STATUS,INVENTORY}.md`
     are cited from Swift sources (`Strand/Data/*`, `AcknowledgementsView.swift`, ...), `project.yml` and
     comments in many files. Moving them means a repo-wide grep-and-replace; the proposal below avoids it.
   - `docs/fork/design/mockup-today.html` is called "binding visual reference" in FORK_GUIDE.
7. **No Markdown outside `docs/fork/` and the upstream tree is fork-only at the root** except `CLAUDE.md` (edited
   upstream file), `SUPPORT.md`, `ATTRIBUTION.md` (both upstream*).

## 2. Inventory

Verdict key: **keep** (current, stays), **move to X**, **merge into X**, **archive** (finished plan/record, keep as
history, move under `docs/fork/archive/`), **outdated** (statements no longer match code; fix or banner).
All dates `2026-12-06` unless stated (see section 0).

### 2.1 Repository root

| File | Purpose | Origin | Verdict |
|---|---|---|---|
| `README.md` | Product overview, downloads | upstream* | keep |
| `CLAUDE.md` | Agent entry: imports `AGENT_RULES.md` and `AGENTS.md` | upstream* | keep (fork-edited, 6 lines) |
| `AGENTS.md` | Upstream contributor/agent guide | upstream* | keep in place, **outdated** (Room, parity contract, Kotlin reimplementation; see section 1.1); overridden by `AGENT_RULES.md` |
| `CONTRIBUTING.md` | Short orientation pointing to `docs/CONTRIBUTING.md` | upstream* | keep; mentions Room (outdated detail) |
| `CHANGELOG.md` (3569 lines) | Upstream-format changelog | upstream* | keep |
| `ATTRIBUTION.md` | Credits, incl. "work adopted from other people" | upstream* | keep (required by AGENT_RULES) |
| `SECURITY.md` | Security policy | upstream* | keep |
| `SUPPORT.md` | How to get help | upstream* | keep |
| `CODE_OF_CONDUCT.md`, `DISCLAIMER.md`, `TERMS.md` | Legal/community text | upstream | keep |

### 2.2 `android/`

| File | Purpose | Origin | Verdict |
|---|---|---|---|
| `android/README.md` | Gradle prerequisites; fork banner on top, rest is upstream's Room/byte-parity text | upstream* | keep; body **outdated** (Room x8, parity). Banner already corrects it |

### 2.3 `docs/` top level, upstream-shared (stay in place)

Fork-edited (upstream*) files need a "fork note" or a docs round; unedited ones are untouched upstream text.

| File | Purpose | Origin | Verdict |
|---|---|---|---|
| `docs/README.md` | Documentation map: current vs historical | **fork** | keep, becomes the single index (see 3) |
| `docs/FORK_GUIDE.md` (2026-12-07) | Fork maintenance: commits, divergence, merge-sync, CI, i18n, docs workflow, redesign | **fork** | keep; split candidate (391 lines): docs section and "Redesign (in progress)" (line 367) stale-prone; drop its duplicate doc map |
| `docs/AGELESS.md` | AgeLess feature/model reference | **fork** | keep in place: linked from `docs/FITNESS_AGE.md` (upstream*) and cited by `decisions.md` and `DETAILS.md`; moving it costs an edit to an upstream-shared file. Add it to the docs/README index (it is missing there) |
| `docs/ARCHITECTURE.md` | System architecture | upstream* | keep; **outdated** (Room mention; has one broken anchor, see 5) |
| `docs/ANALYTICS.md` | Scoring math | upstream* | keep; **outdated** (7 twin/byte-identical statements) |
| `docs/ANDROID.md` | Android status for users, shared-core | upstream* | keep (rewritten for fork, current) |
| `docs/BLE_REVERSE_ENGINEERING.md` | BLE RE notes | upstream* | keep |
| `docs/BUILD.md` | Building NOOP | upstream* | keep; Room mention outdated |
| `docs/CONTRIBUTING.md` | Full contributor guide | upstream* | keep; **outdated** (parity contract x1, twin x7, Room x2) |
| `docs/CROSS_PLATFORM.md` | Platforms and targets | upstream* | keep (rewritten for fork, current) |
| `docs/DATA_MODEL.md` | On-device schema | upstream* | keep; Room x3 outdated |
| `docs/DEVICE_DRIVER_ARCHITECTURE.md` | Pluggable live sources | upstream | keep |
| `docs/DEVICE_SUPPORT_ROADMAP.md` | Device roadmap | upstream* | keep |
| `docs/FAQ.md` | FAQ | upstream* | keep; one "parity contract" statement outdated |
| `docs/FEATURES.md` | Feature guide | upstream* | keep |
| `docs/FITNESS_AGE.md` | VO2max/fitness age model | upstream* | keep |
| `docs/HOMEBREW.md` | Why no cask | upstream* | keep |
| `docs/IOS.md` | iOS install/sign/build | upstream* | keep |
| `docs/LIBRARY.md` | Package reference | upstream* | keep; twin x2 outdated |
| `docs/LIFT_LOG_PROGRAM_IMPORT.md` (+ `lift-log-program-template.xlsx`) | Lift Log import | upstream | keep |
| `docs/OURA_PROTOCOL.md` | Oura BLE protocol | upstream | keep |
| `docs/PRIVACY_SECURITY.md` | Privacy/network boundaries | upstream* | keep |
| `docs/PROTOCOL.md` + `PROTOCOL_{ALARMS,COMMANDS,CONCEPTS,CONFIGURATION,ECG,IMPLEMENTATION,SENSORS,TRANSPORT,UPDATES,WHOOP4,WHOOP5}.md` | WHOOP protocol chapters | upstream (COMMANDS, IMPLEMENTATION, SENSORS, TRANSPORT upstream*) | keep; anchors broken in several (section 5) |
| `docs/PUSH_PROTOCOL.md`, `RAW_DATA_CAPTURE.md`, `RR-OPTIMIZATION.md`, `SAFEGUARDS.md`, `SCOPE.md`, `VALIDATION_PROTOCOL.md`, `WHOOP5_DEEP_DATA.md`, `WHOOP5_OPTICAL_EXPERIMENT.md`, `sleep-heart-rate-contrast.md` | Reference/experiment records | upstream (SAFEGUARDS, SCOPE, WHOOP5_DEEP_DATA upstream*) | keep |

### 2.4 `docs/fork/` (fork-only)

| File | Purpose | Verdict |
|---|---|---|
| `AGENT_RULES.md` | Fork rules overriding AGENTS.md | keep (root of fork docs; referenced by CLAUDE.md, workflows, Swift/Python comments) |
| `STATE.md` (12-07) | Living state of the release work | keep; has "Last updated: 2026-12-07" |
| `decisions.md` (12-07, 2872 lines) | Project memory | keep; stale text reference to `CLAUDE.md` section; consider splitting by year later, not now (cited by line from code) |
| `COACH.md` (1236) | AI coach in full | keep |
| `DETAILS.md` | "For nerds" fork rationale, tools, caching | keep; 6 mentions of twin/parity contract, 1 Room: check wording is history |
| `COPY_GUIDE.md` | How app copy talks | keep (current, gate-related) |
| `LIVE_STRENGTH_WORKOUTS.md`, `MUSCLE_ANALYTICS.md`, `MUSCLE_BALANCE.md`, `MUSCLE_FATIGUE.md`, `MUSCLE_STRENGTH.md`, `EXERCISE_CONTENT_AND_MEDIA.md`, `THIRD_PARTY_NOTICES.md`, `opengym-integration.md`, `health-sync.md` | Current feature/method references | keep. The three 10-line MUSCLE_* files: merge into `MUSCLE_ANALYTICS.md` only if upstream-of-fork tooling does not link them (docs/README and FORK_GUIDE link them; update both). Low value either way |
| `TRAINING_LOAD_PLAN.md` (751) | Training-load plan; "beschlossen; P1-P6, P8 umgesetzt; Phase 2 steps 1-5 built, acceptance week open" | keep as live reference; German; split "plan" from "as built" later |
| `LIQUID_TODAY_REDESIGN.md` (446) | Liquid Today (classic Today, still Mac design); stage 9 QA open | keep (Mac design is current) |
| `old-screens-readiness.md` | Preconditions to flip Forge design to default (decision 2026-11-15) | archive after check: the new design is default since 2026-11-20 (docs/CROSS_PLATFORM.md), so the precondition list is finished |
| `APPLE_WORKOUT_HR_PLAN.md` | German plan, **umgesetzt 2026-09-30** (AI-16, v73) | archive |
| `SETTINGS_REDESIGN_PLAN.md` | German draft of 2026-12-03, "nothing built" | keep for now (open), but check against `android/SETTINGS-PARITY.md`; translate or archive once decided |
| `TESTING-13.0.0.md` | Checklist of the 13.0 testing round | archive (already listed as record in docs/README) |
| `redesign-briefing.md`, `redesign-prompts.md`, `feature-spec.md` | Redesign inputs, German; feature-spec self-describes as prototype | archive `redesign-briefing` and `redesign-prompts` (decisions.md says the latter is superseded). **`feature-spec.md` stays**: `StrandTests/ActivityStatusTests.swift` and `BaseCardStatementTests.swift` pin its sections 1 and 2 by path, and its section 1 is still valid |
| `design/design-spec.md`, `design/mockup-today.html`, `design/mockup-heute.html`, `design/references/*` | Prototype visual spec | archive (FORK_GUIDE calls mockup-today "binding"; the Forge design replaced it on iPhone, so reword that line first) |
| `design/weight-tracker-qa-2026-11-27.md` | Dated QA | archive |
| `today-ui-fixes-2026-10-03.md`, `health-sleep-export-crash.md`, `workout-background-test.md` | One-off work notes | archive (docs/README already calls them records) |
| `cardio-i18n.md`, `momentum-i18n.md`, `plans-i18n.md`, `i18n-echo-worklist.txt` | German translation-import notes for specific features | archive (move together into `archive/i18n/`) unless a gate reads them (not found) |
| `code-health/2026-10-10.md/.json`, `2026-10-14.md/.json` | Generated reports; tool writes there | keep location (tool path), but label as history |
| `food-data/README.md` | Food data sources and ODbL attribution | keep (cited by `food-packs.yml`) |
| `research/ecg-ppg-reference.md`, `openstrap-ecg-adaptation.md`, `sideload-folder-picker.md` | Investigations | keep in `research/` (already filed); broken link in first one (section 5) |
| `releases/*.md` (24 files, v9.2.1-dx-beta to v13.1.0) | Fork release notes | keep path (publish workflow reads it) |
| `agent-runs/2026-12-08/` | Agent outputs per run (new) | keep; this file lives here |

### 2.5 `docs/fork/android/`

| File | Purpose | Verdict |
|---|---|---|
| `STATUS.md` (372) | Running state and open steps | keep (current) |
| `PLAN.md` (decided 2026-10-24) | Why Android on shared core; phases | keep (cited by `project.yml` and AGENT_RULES) |
| `CORE-ONLY-PLAN.md` (2026-11-01) | Room removal | keep (cited by AGENT_RULES); mark finished |
| `INVENTORY.md` | B1 inventory: what moved into core | keep in place: `StrandCore.swift` (doc comment) and `Tools/check_platform_parity.py` cite it by path; mark phase B finished at the top |
| `PARITY-PLAN.md` (German) | "Kern vollständig, App angeglichen" plan | archive after STATUS covers the open items |
| `FORGE-PARITY.md` (254) | New iOS design on Android; goal 2026-11-09 | keep until Forge parity is closed; then archive |
| `PARITY-2026-12-05.md` | Parity inventory for iOS changes 12-03..12-05 | keep (package 4 working list); archive after package 4 |
| `SETTINGS-PARITY.md` (751) | Settings iOS vs Android | keep (package 4 working list) |
| `COACH-PARITY.md` | Coach iOS to Android table | keep |
| `MOMENTUM-UI.md` | Android Momentum presentation | keep (or merge into FORGE-PARITY) |
| `CONNECTION-CHECK.md` | Android connection regression notes | archive unless regression still open (verify) |
| `SKIP-SPIKE.md` | Skip spike 2026-10-25 | archive (spike finished; Swift SDK path chosen) |
| `TESTING.md` | How testers report problems | keep (linked from docs/ANDROID.md and docs/README) |
| `screen-map.json` | Parity gate input | keep, **cannot move** |

### 2.6 Release notes (per-file listing)

All keep. Upstream-era notes in `docs/releases/` (upstream, 41 files, v7.0.0 to v12.0.0) stay put. Fork notes in `docs/fork/releases/` (24 files) stay put because `publish-ios-release.yml` and `Tools/appchangelog-gen.py` derive the version from the filename. Dates: 2026-12-06 except `v13.1.0.md` (2026-12-07).

- `docs/releases/` (upstream): v10.0.0.md, v10.1.0.md, v10.5.0.md, v10.6.0.md, v11.0.0.md, v11.1.0.md, v11.5.0.md, v11.6.0.md, v11.7.0.md, v11.8.0.md, v12.0.0.md, v7.0.0.md, v7.0.1.md, v7.0.2.md, v8.0.0.md, v8.0.1.md, v8.1.0.md, v8.2.0.md, v8.2.1.md, v8.2.2.md, v8.3.0.md, v8.3.1.md, v8.3.2.md, v8.3.3.md, v8.3.4.md, v8.4.0.md, v8.5.0.md, v8.5.1.md, v8.5.2.md, v8.6.0.md, v8.6.1.md, v8.6.2.md, v8.7.0.md, v9.0.0.md, v9.0.1.md, v9.0.2.md, v9.1.0.md, v9.2.0.md, v9.2.1.md, v9.3.0.md, v9.3.1.md
- `docs/fork/releases/` (fork): testing-13.0.0.md, v10.1.0.md, v10.1.1.md, v10.1.2.md, v10.5.0.md, v11.8.1.md, v11.8.2.md, v11.8.3.md, v11.8.4.md, v11.8.5.md, v12.0.1.md, v12.1.0.md, v12.1.1.md, v12.1.2.md, v12.2.0.md, v12.2.1.md, v13.0.0.md, v13.1.0.md, v9.2.1-dx-beta.md, v9.2.2-dx-beta.md, v9.3.0-dx-beta.md, v9.3.1-dx-beta.md, v9.3.2-dx-beta.md, v9.3.3-dx-beta.md

One-line purpose for each: release notes of that version (title line `# NOOP v<version>` upstream, `# NOOP AI/Forge <version>` fork). `docs/fork/releases/testing-13.0.0.md` is the testing-build note, not a release.

### 2.7 `docs/superpowers/` (upstream, 28 files, all 2026-12-06, none fork-edited)

Upstream's dated design specs and implementation plans (June to July 2026). Verdict for every file: **keep in place** (upstream tree; do not touch). They are history and describe the independent Kotlin/Swift twin world, so they are **outdated as current guidance** by definition; `docs/README.md` already files them under "Historical records". One fork-only file sits in the same folder:

| File | Purpose | Origin | Verdict |
|---|---|---|---|
| `docs/superpowers/specs/2026-09-09-body-metrics-and-energy-planning.md` | Body metrics and energy planning — design | fork | keep (a fork-only spec inside upstream's folder: move to `docs/fork/specs/` so `superpowers/` stays pure upstream) |

The other 27, by title:

- `plans/2026-06-27-oura-live-api-import-1-foundation.md`: Oura Live API Import — Plan 1: Foundation (pure parsers + raw stor
- `plans/2026-06-27-oura-live-api-import-2-network-auth.md`: Oura Live API Import — Plan 2: Network + Auth (app target)
- `plans/2026-06-27-oura-live-api-import-3-orchestration-ui.md`: Oura Live API Import — Plan 3: Orchestration + Writer + Connect UI
- `plans/2026-06-29-oura-local-ble-architecture.md`: NOOP Local Oura BLE Source — Architecture + Ordered Implementation
- `plans/2026-07-10-android-sleep-stage-timeline.md`: Android Sleep Stage-Timeline Rows (iOS #988 port) — Implementation
- `specs/2026-06-12-charge-effort-rest-scoring-design.md`: NOOP scoring — "Charge / Effort / Rest" design
- `specs/2026-06-12-windows-port-design.md`: NOOP for Windows — Design & Implementation Plan
- `specs/2026-06-16-light-theme-design.md`: Light Theme (System / Light / Dark) — Design Spec
- `specs/2026-06-19-v5-haptic-biofeedback-design.md`: NOOP v5 — Haptic Biofeedback ("the strap that breathes you down")
- `specs/2026-06-19-v5-health-records-design.md`: NOOP v5 — Health Records ("Lab Book") Design Spec
- `specs/2026-06-19-v5-insights-correlation-engine-design.md`: NOOP v5 — Insights & Correlation Engine design
- `specs/2026-06-19-v5-local-multi-device-fusion-design.md`: NOOP v5 — Local Multi-Device Fusion ("One Honest Health Record")
- `specs/2026-06-19-v5-raw-signal-ai-coach-design.md`: NOOP v5 — Raw-Signal AI Coach (design spec)
- `specs/2026-06-19-v5-rhythm-screening-design.md`: NOOP v5 — "Rhythm" experimental irregular-rhythm screening — des
- `specs/2026-06-19-v5-skin-temp-suite-design.md`: NOOP v5 — Skin-Temperature Suite (codename Strand)
- `specs/2026-06-19-v5-umbrella-design.md`: NOOP v5 "Strand" — Umbrella Design Spec (IA · Design Language · 
- `specs/2026-06-20-sleep-guidance-explainability.md`: Sleep & Recovery Guidance / Explainability Layer — Design
- `specs/2026-06-20-sleep-module-overhaul.md`: Sleep Module Overhaul — Diagnosis & Redesign
- `specs/2026-06-22-whoop-design-language.md`: WHOOP Design Language — reverse-engineered reference (2026-06-22)
- `specs/2026-06-27-oura-live-api-import-design.md`: Oura live API import — design
- `specs/2026-06-29-oura-onboarding-ux.md`: NOOP Local Oura Support - Factory-Reset-and-Adopt
- `specs/2026-07-04-live-sessions-design.md`: Live Sessions — Design Spec
- `specs/2026-07-10-android-sleep-stage-timeline-design.md`: Android Sleep "Stage breakdown" — mirror iOS #988 stage-timeline r
- `specs/2026-07-10-apple-health-highres-writeback-design.md`: Apple Health high-resolution write-back — design
- `specs/2026-07-10-predictive-battery-alert-design.md`: Predictive low-battery notification — design
