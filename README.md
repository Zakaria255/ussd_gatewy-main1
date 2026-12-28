# KaamilPay USSD agent (`kaamilpay-ussd-agent`)

The Android cashier app of the KaamilPay USSD gateway (phase u7). A company phone with a provider SIM runs it day
and night: it **forwards provider SMS** to the gateway (pay-ins) and **executes USSD jobs** the gateway hands out
(pay-outs, name checks). It decides nothing: it types the steps the gateway sends, reports every screen raw, and does
what the answer says (UD-10). It never dials a job twice and never resumes a job after a restart (UD-9).

Specs: `specs/features/phase-u7-android-agent/`, gateway contract §5 and §7, standards §13.

## 1. Build

Requirements: JDK 17 or newer (the build machine uses Temurin 21), the Android SDK with platform 36 and build-tools
36 (`ANDROID_HOME` or `sdk.dir`). The Gradle wrapper downloads Gradle 9.3.0 itself.

`local.properties` (git-ignored, one per machine):

```properties
sdk.dir=C\:\\Users\\<you>\\AppData\\Local\\Android\\Sdk
# Debug builds only. Default: the emulator's view of this PC.
ussd.gateway.baseUrl=http://10.0.2.2:8087/api/ussd/v1/
# A real phone on the same Wi-Fi as the PC running the gateway:
# ussd.gateway.baseUrl=http://192.168.1.20:8087/api/ussd/v1/
```

| Command (from `kaamilpay-ussd-agent/`) | What |
|---|---|
| `./gradlew testDebugUnitTest` | all unit and guard tests (contract snapshots, session, outbox, job runner, secrecy, theme, manifest) |
| `./gradlew assembleDebug` | `app/build/outputs/apk/debug/app-debug.apk` (clear text allowed, for a local gateway) |
| `./gradlew lintDebug` | Android lint, no errors allowed |
| `./gradlew assembleRelease -Pussd.gateway.baseUrl=https://<host>/<context>/api/ussd/v1/` | the release APK (see §7) |

A release build with an `http://` or empty address stops with *"Release build refused: https required"*.

## 2. Install

```sh
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

The app is side-loaded on company phones only (no Play Store). Play Protect may warn about an app that reads SMS and
uses accessibility: choose *Install anyway*. Re-installing over an existing install (`-r`) keeps the sign-in.
**Uninstalling or clearing the app's data makes a new install id**: an operator must then unbind the phone's login in
the portal (Devices → Unbind) before it can sign in again.

## 3. First run

1. In the portal (USSD → Devices) an operator creates the phone and its login; the portal shows the password once.
2. Open *KaamilPay agent*, type the login and the password, press **Sign in**. The first sign-in binds the login to
   this phone (another phone with the same login gets "bound to another phone").
3. The **set-up checklist** appears. Press each red row's button and allow what it asks (§4). The list only shows
   the rows the phone needs: SMS for a phone with pay-in listeners, phone calls and the USSD reader for a phone with
   a USSD provider.
4. When every row is green the **status screen** shows. The notification *"KaamilPay agent is running"* stays in
   the status bar while the phone works.

## 4. Permissions per Android version

| Row | Android 8–9 (API 26–28) | Android 10–12 (29–32) | Android 13 (33) | Android 14–16 (34–36) |
|---|---|---|---|---|
| Receive SMS | runtime prompt | runtime prompt | runtime prompt | runtime prompt |
| Make phone calls | runtime prompt | runtime prompt | runtime prompt | runtime prompt |
| USSD reader (accessibility) | Settings → Accessibility → *KaamilPay agent USSD reader* → On | same | **first** App info → ⋮ → *Allow restricted settings*, then Accessibility | same as 13 |
| Notifications | not asked | not asked | runtime prompt | runtime prompt |
| Run in the background | battery optimisation exemption prompt | same | same | same |

Manufacturer extras (not checkable by the app): on Xiaomi / Redmi also enable *Autostart* and set battery saver to
*No restrictions*; on Samsung add the app to *Never sleeping apps* (Battery → Background usage limits). The
foreground service is of type `dataSync` up to Android 13 and `specialUse` from Android 14 (a `dataSync` service is
stopped after 6 hours a day on Android 15 and may not start at boot there).

## 5. SIM set-up

- Put the provider SIM (EVC Plus, Sahal, …) in the phone; on a dual-SIM phone make it the **default SIM for calls**
  (Settings → SIM manager → Calls). The agent dials with the default SIM and cannot choose one.
- The provider's pay-in SMS must arrive on this phone (the SIM whose wallet number the portal shows for the phone).
- The sender ids the app keeps (for example `192`) come from the gateway profile; every other SMS is ignored and
  never stored.
- The PIN is set in the portal (Devices → PIN), never on the phone. The phone receives it inside a job, types it, and
  forgets it when the job ends; it is never stored, logged or shown.

## 6. Reading the status screen

| Line | Meaning |
|---|---|
| **Online / Offline** (green / orange) | the last heartbeat reached the gateway; *Last heartbeat* says when. Offline: the phone retries by itself (back-off up to 60 s) |
| Device, Client | the phone's code and name, the client it works for |
| Can do | pay-outs, name checks, SMS from which providers — as the gateway profile grants |
| USSD SIM | last three digits of the USSD wallet number |
| SMS waiting to be sent | the outbox: SMS stored on the phone and not yet acknowledged by the gateway. They are kept until sent (7 days at most) |
| Current job | type, reference and step n of m of the running job; *None* between jobs |
| Run pay-outs and name checks / Forward SMS | switches to pause a capability on this phone only; a paused capability is reported to the gateway as not ready (SMS are still stored) |
| Sign out | ends the session; waiting SMS stay and are sent after the next sign-in of the same login (another login deletes them) |

*Activity* lists the last 200 events (job steps with their verdict, SMS stored and forwarded) without PINs, SMS texts
or customer names. *About* shows the app version, the gateway address and the start of the install id.

Messages on the sign-in screen: *Session ended* (30 days over, or the operator ended it), *switched off*
(`KPU-1008`), *bound to another phone* (`KPU-1015`, unbind in the portal).

## 7. Signed release

1. Create a keystore once, kept outside the repository (never commit it):

   ```sh
   keytool -genkeypair -v -keystore C:\keys\kaamilpay-agent.jks -alias kaamilpay-agent -keyalg RSA -keysize 4096 -validity 10000
   ```

2. Put the four values in `%USERPROFILE%\.gradle\gradle.properties` (outside the repository):

   ```properties
   kpu.agent.signing.storeFile=C:/keys/kaamilpay-agent.jks
   kpu.agent.signing.storePassword=...
   kpu.agent.signing.keyAlias=kaamilpay-agent
   kpu.agent.signing.keyPassword=...
   ```

3. Build with the production address (HTTPS only, the build refuses anything else):

   ```sh
   ./gradlew assembleRelease -Pussd.gateway.baseUrl=https://<host>/<context>/api/ussd/v1/
   ```

   The APK is `app/build/outputs/apk/release/app-release.apk` (minified with R8, no clear text, no debug log lines).
   Without the signing values the build makes `app-release-unsigned.apk`. Keep the keystore: an update must be signed
   with the same key, otherwise the phone needs an uninstall (and an unbind).

## 8. How it behaves (the rules worth knowing)

- **SMS are never lost quietly**: a provider SMS is written to the phone's database before any network call and
  deleted only when the gateway acknowledged it (duplicates included). No data → the SMS waits; it is sent when the
  connection returns (back-off 5 s doubling to 5 min).
- **One USSD session at a time**; the phone claims a job only when the USSD reader is on, the call permission is
  granted and no other USSD dialog is open.
- **Never re-dial**: after a crash, reboot, force-stop or app update the phone tells the gateway it restarted
  (`APP_RESTARTED`) and drops the old job; the gateway queues it again or sends it to manual review. A step report
  that is lost is resent unchanged; the step is never typed again.
- **The dialog is read, not guessed**: after each input the phone waits up to `ussdStepTimeoutSeconds` for a *new*
  screen; when none comes it reports *no screen*, never an older screen.
- Everything changeable (intervals, timeouts, batch size, button labels) comes from the gateway profile
  (`device.*` parameters); the phone reloads it when the heartbeat shows a new profile version.

## 9. To confirm on a real phone

Emulators cannot run USSD. These points are written from the previous app that runs on the company phones and must be
checked on each phone model (validation §3):

| Point | What the agent does | If it fails |
|---|---|---|
| Finding the USSD dialog | a window without dialer keys that has a *send* button, or an input field with a *cancel* button (labels from `device.ussd.send-labels` / `cancel-labels`, lower-case) | add the phone's button words to the gateway parameters |
| Screen text | every text of the dialog except buttons and the input field, top to bottom | compare with the portal's step texts; adjust the templates |
| A final message with only *OK* | read normally (OK is a send label) | add the label |
| The "USSD code running…" popup | ignored (no send button) | — |
| Closing | presses a cancel-label button, otherwise the system *back* action | add the label |
| Dual SIM | the default SIM for calls is used | set the default SIM |

## 10. Emulator smoke run (no USSD)

```sh
emulator -avd Pixel_4_API_30 -no-snapshot -no-audio -no-boot-anim
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb emu sms send 192 "Waxaad \$5 ka heshay ..."       # an SMS from a listened sender id
```

Sign in with a device login of the local gateway (`http://10.0.2.2:8087`); the status screen shows online and the
outbox; the injected SMS appears in the gateway's messages (U-ADM.41).
