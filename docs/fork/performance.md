# Speed: what is measured and how to read it (W2-7, 2026-12-18)

The app review asked for speed to be measured and published: cold start, tab switch, opening a sheet. It also
found that Today loaded visibly empty: the first screenshot after a start showed three empty rings and six tiles
reading "No data yet", and seconds later the values. Loading and empty looked the same.

This page says what the app now measures, how to record it on a real phone, what the first numbers are, and what
was found and changed on the way.

Analysis migration required: no (instrumentation, a loading state and one read that now waits for the store's
first refresh; no stored or derived value changes).

## The four intervals

Both phones write the same four names, so one table compares them.

| Name | Starts | Ends |
|---|---|---|
| Launch to Today | iPhone: `StrandiOSApp.init`, the app's first line. Android: `NoopApplication.onCreate`. | Today's first full read is on screen. iPhone: `ForgeTodayView.load` finished (rings, tiles' day, timeline). Android: the first frame after `ForgeTodayScreen` read the day from the core. |
| Core first snapshot | iPhone: the repository's first refresh starts (`Repository.performRefresh`, store open included). Android: Today's first read from the core (`CoreRead.open`, the day and its baselines). | iPhone: `Repository.loaded` turns true. Android: that read returned. |
| Tab switch | A tap (or swipe on iPhone) on another tab. | iPhone: the chosen tab's root appeared. Android: the first frame after the shell switched tabs. |
| Plus sheet | A tap on Plus (the Add sheet), on any tab. | iPhone: the sheet's content appeared. Android: the sheet's first frame. |

On the iPhone "Launch to Today" also carries one event, **Today first frame**, when Today first appeared. The gap
between that event and the end of the interval is the time the page spent reading, the gap before it is the launch
itself.

Each interval is measured once per occurrence; a second begin before the end is ignored (Launch, snapshot, Plus) or
replaces the open one (Tab switch, so only the last tap counts). Nothing is written while no tool records: an
iPhone signpost and an Android trace section cost next to nothing when nobody listens.

Code: `Strand/App/NoopSignposts.swift` (iPhone and Mac), `android/app/src/main/java/com/noop/NoopTrace.kt`.

## Recording on the iPhone

1. Build and install on a real phone (the simulator says nothing about a phone's speed). A Debug build is slower
   than a Release build; say which one a number comes from.
2. Instruments, template **App Launch** (it includes Points of Interest). Choose the phone and NOOP Forge, record,
   let Today fill, switch tabs a few times, open and close Plus, stop.
3. The **Points of Interest** track shows the intervals under subsystem `NOOP`. Their durations are the numbers.
   For a cold start, end the app in the app switcher first; iOS may also keep a prewarmed process, so take the
   median of several launches.

From the command line the same recording is
`xcrun xctrace record --template 'App Launch' --device <device id> --launch -- <path to NOOP Forge.app>`; open the
`.trace` it writes in Instruments.

## Recording on Android

The sections are async trace sections (`Trace.beginAsyncSection`), which exist from Android 10.

1. Install a debug or a release build. App trace sections are recorded only for an app that is debuggable or
   profileable; the release build is profileable from Android 10 on (`<profileable android:shell="true"/>`,
   owner's yes 2026-12-18), without being debuggable.
2. Android Studio, Profiler, **System Trace**, or Perfetto (`ui.perfetto.dev`, "Record new trace") with
   "Atrace userspace annotations" on and the app's package (`io.github.dx23876.noop`) under "App tracing".
3. The sections appear on the app's process track under their names.

For a cold start, stop the app first (`adb shell am force-stop io.github.dx23876.noop`) and start it from the
launcher while recording.

## First numbers

Not measured yet. This package could not build or run the apps (the coordinator builds once after the merge), and
no number is written here that was not measured. The table is filled from the first recording on the owner's
phones:

| Interval | iPhone (model, build) | Android (model, build) |
|---|---|---|
| Launch to Today | – | – |
| Core first snapshot | – | – |
| Tab switch (median) | – | – |
| Plus sheet (median) | – | – |

## Loading is not empty

One rule on both phones: `LoadPhase` (StrandDesign, iPhone) and `ForgeLoadPhase` (Android) answer whether a figure
is loading, empty or ready. A value shows whenever there is one; without one, the tile says "No data yet" only once
its read has finished. Until then it draws calm bars in the shapes of the figure and its line (`LoadingBar`,
`ForgeLoadingBar`), no spinner, and VoiceOver and TalkBack say "loading".

Where it applies:

- Today's tiles. iPhone: each measure tile knows when its own history was read; a nightly vital waits for the
  shared vitals snapshot built from the loaded store; Last night waits for its nights. Android: the tile area is
  loading until the day, the latest values and the tiles' histories have come back once (`LocalForgeLoading`).
- The Health tab's vitals and measure tiles on both phones, and on Android the vitals line above them ("No
  readings yet" only after the days were read).
- Today's rings already had their loading look (wave 1, item 5). What made them empty on a full phone: on the
  iPhone, `ForgeTodayView.load` could run before the repository's first refresh, read an empty `repo.days` and draw
  three "no data" rings until the refresh landed. It now waits for that refresh (`reloadKey` moves when it lands),
  so the rings keep their loading look or the cached ones until then.

## What blocks the first frame (read from the code, not yet measured)

Changed, because it was clearly safe:

- The Today read before the store's first refresh (above): it did work that was thrown away and drew a false empty
  state.

Not changed, to be measured with the intervals above first:

- **iPhone, `StrandiOSApp.init`.** A long synchronous list runs before the first scene. Two items in it read files
  on the main thread: `AppModel()` builds `AICoachEngine`, whose init decodes every saved coach conversation
  (`CoachConversationStore.load()`), and creating the engine touches `CoachSemanticMemory.shared`, which opens its
  SQLite index and runs its migrations on the main actor. Both grow with use. If "Launch to Today" minus "Today
  first frame" is small but the frame itself comes late, these are the first to move: restore the conversations
  asynchronously, and open the index lazily on first use.
- **Android, `NoopApplication.onCreate`.** `SwiftCore.start`, `CoreDb.init` and `QuietHoursDnd.restore` run on the
  main thread. The first must (the core's main actor binds there); the other two are worth timing.
- **Today's tiles read one by one.** Each measure tile asks the store for its own history; six tiles are six reads
  queued on the single store connection behind the repository's refresh. One batched read for all placed tiles
  would shorten the time the placeholders stand.

## The language model

The finding "the language model sits in every install" is out of date. Since 2026-12-12 the coach memory's
embedding model (Nomic Embed v2, `nomic-embed-text-v2-moe.Q4_K_M.gguf`, 344 MB to download, 328 MB on disk) is no
longer inside the app on either phone. It is downloaded only when the wearer asks for it, on the coach memory row in
the setup or in the coach's settings, and only while the coach and its memory are on (`CoachMemoryModelDownload`,
`CoachMemoryModel`). Constructing the provider does not touch the file; it loads when the coach opens, in a
background window the system grants, or on every return to the app when the wearer chose "Memory always ready".

What every install still carries is the llama.cpp runtime that runs the model: on the iPhone `llama.xcframework`
(release b9623; the device slice of the local build is 4.8 MB uncompressed), on Android `libllama` and the ggml
libraries for arm64 (size not measured here). The runtime is only loaded into memory when the model is.

Recommendation: no change to the model. If the runtime's few megabytes ever matter, it could be weak-linked and
loaded only when the model is installed, but at this size it is not worth the risk now.

## Open

- Fill "First numbers" from the first recording on both phones, Release and Debug named.
- Android release builds are profileable since 2026-12-18 (the owner's yes), so a release recording is possible.
