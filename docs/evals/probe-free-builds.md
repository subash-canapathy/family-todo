# Evals: probe of what the free builds allow

- Issue #79, story 1.2, task 1.2d in the [build plan](../architecture/build-plan.md). Written on 2026-12-28, before the probe was run; the results were added the same day.
- Spec: PLAN.md Part B sections 1, 3, 4 and 5; Amendments 6 and 8; [ADR 0003](../decisions/0003-distribution-signing-release.md) (RS4); [reminders-design.md](../architecture/reminders-design.md) sections 1 to 3 (RM7, RM9, RM10);
  [stack-comparison.md](../architecture/stack-comparison.md) (ST3).
- Under test: the temporary page "System checks" in `lib/probe/`, opened by a button in the test app. All its data is made up.
- Persona: **Family**, someone moving from To Do who installs the free builds and expects to stay signed in, be reminded on time and see a widget.
- An eval passes only if everything under "Pass when" is true on every system it names. Note each system separately. Anything not run is "not run", never "pass".
  With each result, write down the system version, the app build and the evidence: a log, a screenshot or the words heard.

## Checked in CI

The runners are Windows, macOS (ad-hoc signed app) and Android emulators with API 29 and a recent API. A step that waits for a click nobody can make has a time limit, and reaching it is a failure.

| Id | Where | Steps | Pass when | Result |
|---|---|---|---|---|
| PR-1 | Windows, both Androids | Press "Save a made-up secret"; end the app fully; start it again | The new process reads back exactly the same secret | passes on Windows, Android 10 and Android 16 |
| PR-2 | macOS, ad hoc | The same, once with the data protection keychain and once with the login keychain | At least one keychain gives back the same secret, with no password window. The result or error code of each is noted | passes with the login keychain. The data protection keychain refuses: -34018, "a required entitlement isn't present" |
| PR-3 | macOS, ad hoc | After PR-2, replace the app with the same app under a new version number, signed again ad hoc; start it | A keychain that passed PR-2 still gives back the same secret, with no password window | **fails:** macOS shows a password window ("Family ToDo wants to use your confidential information…") and the read waits for it. Signing both versions with one certificate of our own gives the same window |
| PR-4 | Windows, unpackaged | Press the notification button; close the window; wait | The process is still running with no window, and 20 to 80 seconds after the press Windows has the notification in its own list (the package never reports a failure). This doesn't show that a banner was seen | passes |
| PR-5 | macOS, ad hoc | The same | The same, and macOS lists the notification as delivered. If permission can't be given on the runner, the answer macOS gave is noted and the result stays "not run" | the app ran on without a window and was 14 ms late: passes. Delivery: not run, nobody could answer the permission prompt |
| PR-6 | Both Androids | Allow notifications and exact alarms where the system asks; set the alarm; kill the process, without a force-stop; wait | The process is gone before the alarm is due. The notification is posted within 1 minute of the due time | passes: 39 ms late on Android 10, 57 ms on Android 16 |
| PR-7 | Both Androids | The same, with Doze forced before the alarm is due and kept on | The same, and the phone is still in Doze when the notification is posted | passes: 34 ms and in a later run 4.6 s late on Android 10, about 60 ms on Android 16 |
| PR-8 | Recent API | Take away the exact alarm permission; open the page; press the alarm button | The page says in words that the permission is missing. Nothing crashes, and the page doesn't claim that an exact alarm is set | passes on Android 16 |
| PR-9 | Both Androids | Add the widget through the system's "add widget" dialog; kill the process, without a force-stop; look at the home screen | The widget still shows the made-up task while the process is gone | passes on both |
| PR-10 | Both Androids | After PR-9, tap the widget | The app opens without a crash | passes on both |

## Checked only by hand, by the owner or a helper, on a build from CI

| Id | Where | Steps | Pass when | Result |
|---|---|---|---|---|
| PR-11 | A real phone, Android 14 or later, APK installed by hand | Do PR-1 and PR-6 to PR-10, swiping the app away in PR-6. For PR-7, force Doze from a computer | Each passes as written above. The phone's maker and model are noted | not run |
| PR-12 | Windows 11, from the unpacked zip | Do PR-4 and watch the screen, with "Do not disturb" off | A banner is seen within 80 seconds of the press, with the app's name and the right text | not run |
| PR-13 | macOS 26 or later, ad hoc, downloaded | Press the notification button for the first time; allow notifications; close the window; wait | The permission prompt appears once and names the app. A banner is seen within 80 seconds of the press | works with a build made on the owner's own Mac (owner, 2026-12-29): the notification came about 20 seconds after the press, and the app then quit by itself. Still to do with a downloaded build |
| PR-14 | The same Mac | Do PR-2 and PR-3, with a local build: `scripts/probe/macos.sh "build/macos/Build/Products/Release/Family ToDo.app"` | They pass as written above, and no keychain password window is seen | not run |
| PR-15 | A real phone with TalkBack | Move to the widget; listen; double-tap | The task's title is heard, with no unnamed parts, and the app opens | not run |

## What the results mean for later stories

Run by [`scripts/probe/`](../../scripts/probe) in the workflow "Probe of the free builds", on Windows Server 2025, macOS 26 and Android emulators (API 29 and 36).

- **12.3a:** `flutter_secure_storage` keeps a secret on Windows and Android. On a Mac it needs the older login keychain (`usesDataProtectionKeychain: false`). After each update macOS asks for the login keychain's password before the new version may read it. See question 1.
- **7.2b, 7.2c:** on Windows the hidden app keeps running, and `flutter_local_notifications` registers the unpackaged app with Windows itself (name, activator and the path of the program).
  Its `show()` never reports a failure. The path is stored on each start, so if someone moves the unzipped folder, a click on an old notification does nothing until the app has been started again.
- **7.2a, 7.2c:** on a Mac the app keeps running after its window closes. An ad-hoc app may show notifications: the owner saw one on 2026-12-29 (PR-13). A downloaded build still has to show the same before the first release. In CI, macOS counted the notification as delivered although it wasn't allowed, so that count proves nothing.
- **7.3a:** our own Kotlin alarm comes on time with the app's process gone, also in Doze. Android 10 was not tried with two alarms within nine minutes in Doze; Android's documentation says the second can be held back.
- **11.1a:** the system's own "add widget" window works from inside the app.
- **Costs:** `flutter_local_notifications` makes Android need `compileSdk` 37 and desugaring, and `flutter_secure_storage` brings in `jni`, which needs the Android SDK to build. The two permissions in the Android manifest stay for the real reminders.
- **Removal:** the first of 7.2a, 7.2b, 7.3a, 11.1a and 12.3a that replaces a part removes that part. The last one removes `lib/probe`, `scripts/probe`, `probe.yml`, the Kotlin folder `probe` and its lines in `MainActivity.kt` and the manifest, and both `probe_widget.xml` files.

## What a failure means

Repeat a failed step once and rule out a mistake in the probe first. No failure changes the plan by itself: the results go to the owner.

| Failed | Later story | Meaning |
|---|---|---|
| PR-1 | 12.3a | People would have to sign in again after each start on that system. Another way to reach the system's safe store is needed before sign-in is built |
| PR-2 | 12.3a | The free Mac build can't keep people signed in. ADR 0003 then moves the paid Apple membership earlier |
| PR-3 only | 12.3a | Mac users would sign in again, or see a password window, after every update. The owner decides (question 1) |
| PR-4, PR-12 | 7.2b, 7.2c | If the app stops or is late, 7.2b must solve that. If only the notification is missing, 7.2c must register the app with Windows itself |
| PR-5, PR-13 | 7.2a, 7.2c | If the app stops or is late, 7.2a must solve that. If macOS refuses an ad-hoc app, Mac reminders need a signed build or can only show inside the app |
| PR-6, PR-7 | 7.3a | Android reminders rest on this alarm, so ADR 0004 is looked at again before 7.3a starts. A failure on one maker's phone only becomes help text in setup |
| PR-8 | 7.3a | The permission check must be fixed before the later-alarm fallback is built on it |
| PR-9, PR-10, PR-15 | 11.1a | The widget's Kotlin approach, its tap or its labels must be solved before 11.1a starts |

**Out of scope:** opening a task by clicking a notification, the tray and menu bar icons, starting at sign-in, setting alarms again after a reboot, the late fallback alarm, live widget data, and real sign-in. A pass here doesn't close RS4, RM7, RM9, RM10 or ST3.

## Open questions

1. RS4 only asks that the secret survives a restart. After each update of the free Mac build, people get a password window. Is that acceptable? The owner decides before 12.3a (ADR 0003).
   A free certificate that we make ourselves doesn't avoid it. The other ways are to sign in again after each update, or to join Apple's paid programme earlier (ADR 0003 already says so for a failure of this kind; not tried here).
2. No spec gives a time limit for Windows notifications. These evals use 60 seconds after the due time, as RM3 does for macOS.
