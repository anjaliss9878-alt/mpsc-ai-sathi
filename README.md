# mpsc_combine_ai

A new Flutter project.

## Mission web checkout

The Home offer and the Mission 30-Day Plan use the same web-only Cashfree flow.
The crash-course browser and paid-content lock screens also show this ₹99
checkout offer. "View syllabus / Free preview" only opens the course browser;
it does not grant paid access. Free PYQ attempts are saved for signed-in users.
Production access has no testing override; tests inject access callbacks or
seed enrollment and entitlement records.
Checkout redirects in the current tab (`_self`). Android uses Google Play
Billing for the same ₹99 course; iOS keeps the no-op enrollment stub.
A mobile-OTP customer does not need an email for checkout;
internal mobile-login email aliases are not sent as customer email addresses.

Set `SITE_URL`, `CASHFREE_ENV`, `CASHFREE_API_VERSION`, `CASHFREE_CLIENT_ID`,
`CASHFREE_CLIENT_SECRET`, `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, and
`FIREBASE_PRIVATE_KEY` in Netlify Functions environment settings, never in
Flutter defines. Mode accepts `sandbox` or `production` without case/whitespace
sensitivity. The private key accepts real or escaped newlines and surrounding
quotes. `CASHFREE_ENV` is required; there is no default mode. Keep Sandbox
credentials paired with Sandbox mode.

Checkout failures stay visible below the button and in a high-contrast SnackBar.
For support, report only the displayed error code and HTTP status, not tokens
or credentials. Backend logs omit raw provider/SDK errors and response bodies.
After deploying, test with a fresh non-enrolled student in a private browser
session and use Cashfree's documented Sandbox payment details.

Paid content and Storage metadata must be classified before deploying updated
rules; unclassified legacy content fails closed. Existing Firebase Storage
download-token URLs can bypass Storage rules and require separate revocation
and a protected delivery mechanism.

Run the backend regression tests with
`node --test test\mission_payment_functions_test.js`.

### Google Play purchase recovery

After Firebase initializes, every authenticated session (including app startup)
refreshes the UID's entitlement and enrollment from Firestore and silently
restores Google Play purchases on Android. Manual Restore uses the same server
verification endpoint. An unavailable store never removes saved access.
An already-owned Play response also starts a restore automatically.
If Play cannot launch a purchase, the app also checks for an existing purchase.

`verify-play-purchase` verifies and acknowledges the purchase with Google Play
before atomically saving `courseId`, `isPurchased`, `purchaseToken`, `orderId`,
`playOrderId`, and `purchasedAt` in `entitlements/{uid}_mission-24-jan-99`,
with matching metadata in `students/{uid}/revisionCourses/{courseId}`.
The same transaction merges `hasGroupCCourse` and `activeCourses` into
`users/{uid}` and writes `users/{uid}/entitlements/{productId}`. The Home card
listens to the user document for live access updates. These purchase fields are
backend-owned; account deletion removes personal profile fields while retaining
the purchase records.
Restore preserves the original purchase timestamp and course start date.
Tokens remain bound to one Firebase UID; phone/password login must use the
existing linked account, not a new account with a different UID.

Logout only signs out Firebase and clears in-memory billing session state.
It does not delete entitlements, enrollment, profiles, or
`students/{uid}/mistakeBook`. Entitlement writes remain backend-only and student
reads remain restricted to their own UID.

Deploy the updated Netlify function and Android app together. Run regressions:
`node --test test\verify_play_purchase_test.js` and
`flutter test test\play_billing_service_test.dart test\auth_service_delete_account_test.dart`.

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

## Mistake Book

Submitted wrong and skipped questions are saved under
`students/{uid}/mistakeBook` for the student to review. Repeated misses update
the same question even if its options were shuffled. Correct answers in the
revision quiz mark a question mastered; another miss makes it active again.
Only the student can read or write their Mistake Book. Deploy the updated
Firestore rules alongside the app.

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
command above in that case. The student app uses `lib\main.dart`; open `/admin`
directly for the allow-list-protected admin portal. `lib\admin_main.dart` is a
compatibility alias only.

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

## Android releases

The Android application ID is `com.mpscaisaarthi.app`, registered in Firebase
project `mpsc-3f4ef`. Keep `android/app/google-services.json` and the Android
entry in `lib/firebase_options.dart` synchronized with that Firebase app.
Configure Firebase Authentication with the appropriate signing certificate
fingerprints, including the Play app signing certificate for Play installs.
Changing an existing app's application ID creates a separate app, not an update.

Create an upload key once, from the repository root in PowerShell, using the
JDK's `keytool` (add its `bin` directory to PATH if necessary):

```powershell
keytool -genkeypair -v -keystore .\android\app\upload-keystore.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000
Copy-Item .\android\key.properties.example .\android\key.properties
notepad .\android\key.properties
```

Enter the passwords chosen in `keytool` in `android/key.properties`. The
`storeFile` path is relative to `android/app`; use forward slashes or escaped
backslashes for other paths in Java properties files. Keep the keystore and
passwords private and backed up securely; use the existing upload key for
updates, not a newly generated one. Never commit either file. If
`android/key.properties` is absent, release builds use the debug key for local
testing only; they are not suitable for Play upload or production distribution.
An incomplete signing file fails the build instead of falling back.

On Windows, Flutter's bundle verification requires Android SDK Command-line
Tools. If the SDK path contains spaces, set its space-free short path in the
PowerShell session before building (adjust the SDK location if necessary):

```powershell
$sdk = Join-Path $env:LOCALAPPDATA 'Android\sdk'
$env:ANDROID_HOME = (& $env:ComSpec /d /c ('for %I in ("' + $sdk + '") do @echo %~sI') | Select-Object -Last 1).Trim()
```

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tool\flutter_safe.ps1 analyze
.\tool\flutter_safe.ps1 build apk --release
.\tool\flutter_safe.ps1 build appbundle --release
```

Outputs are `build/app/outputs/flutter-apk/app-release.apk` and
`build/app/outputs/bundle/release/app-release.aab`. Verify signing and test
the APK before distribution. The release targets at least Android API 36.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
