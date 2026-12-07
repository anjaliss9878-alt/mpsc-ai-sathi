# mpsc_combine_ai

A new Flutter project.

## Student authentication

Enable both Email/Password and Phone providers in Firebase Authentication and
configure the authorized domains and platform phone verification requirements.
Students log in with their 10-digit Indian mobile number and password; Firebase
uses the internal address `91<number>@mpscaisaarthi.app`. This address is not
an inbox. OTP is used to verify new registrations and mobile password resets,
not ordinary password login. Admin email/password login and email reset remain
available by entering the admin email on the login screen.

Existing email-only accounts are not automatically merged with phone accounts.
An account already linked to a different email must use that email or contact
support; do not overwrite or merge it without verifying ownership.

## Weakness tracker and daily planner

The tracker uses submitted `students/{uid}/testAttempts` and classroom quiz
scores. Group C chapter quick-practice submissions are saved as test attempts.
Accuracy is correct answers divided by attempted answers across submissions.
The tracker and planner do not call an LLM.

Daily plans remain in `students/{uid}/studyPlans/{yyyy-MM-dd}`; existing
Firestore rules allow the owner to write them and the owner or an admin to
read them. For an enrolled Group C student, uploaded course notes are
distributed in upload order across the subject's scheduled days. Reopening
the planner refreshes these tasks while retaining completed tasks. A streak
counts consecutive calendar days with at least one completed planner task,
ending today or yesterday.

AI Classroom uses Gemini `/ai/tts` for generated narration. If synthesis fails
or times out, or the generated audio cannot play, the interactive lecture falls
back to the browser or device speech engine. Press Play to start; browsers may
require a user gesture and an installed Marathi voice. Device speech is not an
audio file, so a muxed video cannot be rendered from the fallback. Check the
console for `[TTS]` and `FreeTtsEngine` diagnostics if voice is unavailable.
The transcript remains available separately.

For a signed-in student, AI Classroom retrieves published, ready notes and
syllabus excerpts for the topic (and the selected subject/chapter when given).
New lessons use up to four excerpts as Gemini context; when excerpts are found,
the classroom regenerates rather than replaying a potentially stale cached
lesson. If none are found, the existing topic-only lesson path remains available.
Grounded responses with missing slide titles, narration, or scene types fail
instead of producing placeholder scenes.

The classroom follows the narration's cue timeline when audio is played or
seeked. Provider character alignment is retained when available; otherwise
slide boundaries are estimates based on narration length, not word-level timing.
The video worker requires both FFmpeg (with `libx264` and AAC) and ffprobe. It
measures the narration file, uses that duration for the slide timeline and
rejects an MP4 whose audio or video track ends early. Netlify TTS processes
long scripts in chunks instead of discarding the remainder; long requests can
still fail explicitly if the provider or serverless runtime times out.

## Running and building Flutter on Windows

The Flutter SDK is installed under `C:\Users\Anjali Shelake\flutter`. Flutter's
native-asset hook launcher can split that SDK path at the space when it invokes
Dart, causing `'C:\Users\Anjali' is not recognized` and `Building native assets
failed`. Use `tool\flutter_safe.ps1` for Flutter commands in this workspace; it
finds the configured Flutter SDK, invokes it through its Windows short path,
and puts that short SDK path first on `PATH` for the command.
The project, Pub cache, and `.dart_tool` may stay in their current locations.

Open PowerShell in the repository root and run:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\tool\flutter_safe.ps1 doctor -v
.\tool\flutter_safe.ps1 pub get
.\tool\flutter_safe.ps1 devices
```

If `flutter` is not on `PATH`, set the SDK location once in that PowerShell
window before running the commands:

```powershell
$env:MPSC_FLUTTER_PATH = 'C:\Users\Anjali Shelake\flutter\bin\flutter.bat'
```

To run the app in Chrome as a normal browser (recommended on lower-memory
machines), start Flutter's web server and open the URL in Chrome:

```powershell
.\tool\flutter_safe.ps1 run --device-id=web-server --target lib\main.dart --web-hostname localhost --web-port 8080 --no-web-resources-cdn
# Open http://localhost:8080 in Chrome after Flutter says the app is being served.
```

For Chrome's Flutter debug integration instead, use:

```powershell
.\tool\flutter_safe.ps1 run --device-id=chrome --target lib\main.dart
```

Chrome debug mode can time out on low-memory machines; use the web-server
command above in that case. Admin and Student users now share
`lib\main.dart`; sign-in routes admins to the portal and all other accounts
to the Student app. `lib\admin_main.dart` is a compatibility alias only.

Build the Web app, or analyze the library:

```powershell
.\tool\flutter_safe.ps1 build web
.\tool\flutter_safe.ps1 analyze lib
```

Check desktop and Android builds with:

```powershell
.\tool\flutter_safe.ps1 build windows
.\tool\flutter_safe.ps1 build apk --debug
```

The Windows build requires Visual Studio with the Desktop development with C++
workload. Android requires the Android SDK and accepted Android SDK licenses;
use `.\tool\flutter_safe.ps1 doctor -v` to see missing prerequisites. A device
can be selected with `.\tool\flutter_safe.ps1 run --device-id=<device-id>`.

The workaround does **not** disable native-asset hooks. If it reports that no
space-free short path exists, use a Flutter SDK directory without spaces, or
have Windows 8.3 short names enabled for that existing directory. The wrapper
does not start the optional AI classroom worker; see
[run_classroom_video_backend.ps1](tool/run_classroom_video_backend.ps1) for
its prerequisites and usage.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
