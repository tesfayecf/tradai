# 0049: Downloads go on in the background, in a foreground service of our own

- **Status:** Accepted; not tried on a phone yet
- **Date:** 2026-12-27

## Context

The first download is 430 to 735 MB for two languages: at 1 MB/s that is 7 to 12 minutes, and nobody
watches a bar that long. Without help from the system a download stops soon after the app leaves the
screen, because Android freezes the process or takes its network away; it goes on by itself when the app is
opened again ([decision 0048](0048-downloads-that-check-themselves-and-go-on.md)). The first brief of
the project asked for WorkManager; [decision 0008](0008-pack-delivery-download-or-folder-import.md)
left it out as an AndroidX library. The owner's brief of 27 December 2026 asks to consider it with
our own Kotlin and no library.

## Decision

- **A foreground service of type `dataSync`**, `DownloadService.kt`, started when the person taps
  Download and stopped when the download ends. It downloads nothing itself: the Dart code goes on in
  the app's process, and the service keeps that process, its network and (with a wake lock, while bytes
  arrive) the processor awake. `MainActivity` hands it two methods of `tradai/native`, `showDownload`
  and `endDownload`.
- **The notification** shows the same words as the screen, in the language of the interface: how much of
  the download arrived, the time left, or that it waits for a connection. It changes once a second at most, on a quiet
  channel. When the download ends while the person is elsewhere, a last notification says that the
  languages are ready, or why it stopped. A tap opens the app.
- **The screen says "You can use other apps meanwhile" only when the system accepted the service.**
  When it does not, the download runs while the app is open, as before.
- **The rules of Android it follows** (read in the official documentation on 2026-12-27):
  - Android 14: the type in the manifest, the permission `FOREGROUND_SERVICE_DATA_SYNC` and the type
    in `startForeground`; no runtime permission.
  - Android 12: a foreground service cannot start from the background. It starts at the tap, when the
    app is visible; a refusal (`ForegroundServiceStartNotAllowedException`) is caught.
  - Android 15: six hours in the background in 24 hours, which begin again when the person opens the
    app. `onTimeout(int, int)` stops the service at once; the download then goes on when the app is
    opened.
  - It starts with `startService` and then puts itself in the foreground. `startForegroundService` obliges the
    service to call `startForeground`, and ending it before that (a download that fails at once)
    crashes the app.
- **The app does not ask for the notification permission here.** Without it (Android 13) the service
  works and the notification stays hidden. The app asks for it with the microphone, as before.

## Rationale

- **Worth it:** the first download decides whether a new person ever talks through the app, it takes
  minutes, and the service is one Kotlin file without a dependency, while everything that can go wrong (drops,
  damage, a full phone) stays in Dart, where it is tested.
- **`dataSync` instead of a user-initiated data transfer job**, which Google recommends for downloads
  that the person starts: those jobs exist from Android 14 on, the app supports Android 7 and later and
  budget phones, so older phones would need this service as well: two mechanisms for one task.
- **The wake lock** is released while the download only waits, so a phone without a connection may
  sleep; the next attempt then comes when the phone wakes up by itself.

## Alternatives considered

- **User-initiated data transfer job (`JobScheduler`):** see above. It is the way out if Google ends
  `dataSync` for this use.
- **WorkManager:** an AndroidX library ([decision 0003](0003-minimal-dependencies-own-platform-code.md)).
- **`DownloadManager` of the system:** no dependency and no service, but it cannot check a digest,
  resume into our files or unpack archives, and it would be a second path beside the one in Dart.
- **Nothing (keep the screen on, or resume when the app is opened):** kept as what happens when the
  service is refused.

## Consequences

- **The Play Console asks about it.** An app that targets Android 14 declares each type of foreground
  service with a description, what an interruption means to the person and a link to a video that shows
  the person starting the download; "Network transfer: Upload or download" is one of the listed uses. The
  microphone service needs the same.
- **The download ends with the activity.** Swiping the app away from the recent apps stops it, and so does
  the back button on Android 11 and earlier, which closes the activity; what arrived is kept.
- Kotlin was written without a compiler at hand: it has to be built and tried on a phone
  ([open questions](../memory/open-questions.md) lists what to try).
