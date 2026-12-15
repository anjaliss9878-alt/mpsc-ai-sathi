# Admin Panel — Setup Guide

MPSC COMBINE AI has a Firestore-backed content layer and an **Admin Panel**
managed through a dedicated route and the same login. This doc covers the one-time setup needed
to use it.

## 1. Architecture at a glance

- **Firebase project**: `mpsc-3f4ef` (already wired into `lib/firebase_options.dart`).
- **App entry point**: `lib/main.dart`. Open `/admin` directly for the Admin
  Dashboard. Signed-in admin users also reach it from the normal entry point
  without student onboarding.
- The course language toggle stores its selection and translated text on the
  device. Existing English fields take priority; missing Marathi text is sent
  to the configured AI backend for translation. If it is unavailable, the
  original text remains visible. Student devices do not write translations to
  Firestore.
- The shared language toggle also applies to planner tasks, Mistake Book
  questions and Weakness Tracker topics and actions. Translations are cached
  locally; unavailable translations can be retried without changing records.
- Release mobile apps default to the production AI backend; `/ai/doubt`
  requires a signed-in Firebase user. Translation requests are batched and
  limited to two concurrent backend calls per translator service.
- **Legacy web launcher**: `lib/admin_main.dart` forwards to `lib/main.dart`;
  new builds should use the shared entry point directly.
- Admin content and student screens share Firestore models/repositories, so
  published changes are visible through live `.snapshots()` streams.
- **Content collections** (all top-level in Firestore):
  `subjects`, `chapters`, `notes`, `mcqs`, `pyqs`, `tests`, `currentAffairs`,
  `videos`, `liveClasses`, `faculty`, `liveClassAttendance`.

Group C pricing is managed in **Group C Course Upload → Pricing & Offer**
and stored on `crashCourses/group_c` as `sellingPrice`, `mrp`, and
`offerLabel`. The student card shows the saved values or an empty state.
The dashboard's **Clear Old Dummy/Starter Data** action deletes only
unchanged, identifiable Group C starter MCQs. It preserves shared syllabus
IDs and edited records; older unmarked samples must be reviewed and deleted
individually in the relevant admin content list.
- **Admin allow-list**: `admin/{uid}` — a Firebase Auth user needs an
  allow-list document for privileged Firestore and Storage operations.
  This collection is **not writable by any client** (see `firestore.rules`),
  so it must be managed from the Firebase Console only.

  > Both the app (`AdminRepository`) and `firestore.rules` / `storage.rules`
  > accept **either** `admin/{uid}` (singular) **or** `admins/{uid}` (plural).
  > Firebase Authentication verifies the email and password. The app routes
  > users with an allow-list document or `users/{uid}.role == 'admin'` to the
  > dashboard. A role alone does **not** grant Firestore or Storage privileges:
  > an allow-list document is still required. A role on a student profile or
  > an email address does not grant admin access. The app checks these records
  > from the server and requires connectivity.
  > Rules enforce access independently, including after an admin is removed.
  > An open admin screen is not automatically closed on allow-list removal;
  > Firestore and Storage reject subsequent privileged operations. All
  > allow-listed UIDs have the same rules-level privileges, regardless of
  > any `role` field on their allow-list document.
  > If Notes Save still returns `permission-denied`, the rules file on the
  > Firebase project is stale — redeploy from this repo (step 2).

## 2. Deploy the Firestore rules

`firestore.rules` + `storage.rules`:
- Allows any signed-in user to **read** all content collections.
- Allows **write** only if the signed-in user's UID exists in `admin/{uid}`
  **or** `admins/{uid}`.
- Keeps that allow-list collection itself read-only-to-self and never
  client-writable.
- `faculty`: read for any signed-in user, write admin-only (same pattern as
  every other content collection).
- `liveClassAttendance`: read for any signed-in user (so both the student's
  own "My Attendance" screen and the Admin "Attendance" screen work); a
  student may **create** only their own attendance record (the new
  document's `uid` field must equal their auth UID); update/delete is
  admin-only.

Deploy it via the Firebase Console (Firestore → Rules tab → paste the
contents of `firestore.rules` → Publish), or with the Firebase CLI if you
have it installed:

```bash
firebase deploy --only firestore:rules,storage
```

Until that deploy succeeds, Admin login can work (client checks `admin/{uid}`)
while Notes create/update/delete still fail with Firestore `permission-denied`.

### Phone OTP setup

The shared login includes phone sign-in for 10-digit Indian numbers (+91).
Before using it:

1. In Firebase Authentication, enable the **Phone** provider and allow India
   in the SMS region policy. Check the project's SMS quota and billing limits.
2. In Authentication → Settings → Authorized domains, add each web domain
   that hosts the app. Web sign-in uses Firebase's invisible reCAPTCHA.
3. Register the Android app's debug and release SHA-1 fingerprints (and
   SHA-256 for Play Integrity) in Firebase project settings. Configure app
   verification for the actual signing keys, including Play App Signing if used.
4. **iOS is not configured in this repository yet.** Register the iOS app,
   run `flutterfire configure` for its actual bundle ID, and add its Firebase
   configuration. In Xcode enable Push Notifications and Background Modes
   for remote notifications, upload an APNs authentication key to Firebase,
   and add the Firebase encoded app ID URL scheme for reCAPTCHA fallback.
   See [Firebase's iOS phone-auth setup](https://firebase.google.com/docs/auth/ios/phone-auth).
5. Deploy the Firestore rules above before enabling the app for users. Phone
   users are routed only after their verified number is synced to `users/{uid}`
   and a missing `students/{uid}` profile is created. Existing profile fields
   and roles are preserved; a sync failure displays a retry option. The `role`
   field alone does not grant backend admin privileges; the UID allow-list
   remains authoritative for Firestore and Storage.

Use Firebase Authentication's fictional test phone numbers for development,
and verify actual SMS and reCAPTCHA on the deployed web domain and physical
Android/iOS devices. Test numbers do not verify real SMS delivery. Existing
non-student or extended `users` profiles require support-assisted account
deletion because their protected fields cannot be safely restored by a client.
Firebase sends phone numbers to Google for abuse prevention; obtain the
appropriate user consent and explain potential SMS charges before use.

## 3. Create your first Admin user

1. Firebase Console → **Authentication** → **Add user** → enter an email +
   password for the admin (or reuse an existing student account's email).
2. Firebase Console → **Firestore Database** → open the `admin`
   collection (create it if it doesn't exist) → **Add document**:
   - Document ID: the new user's **UID** (copy it from the Authentication
     tab, next to the user you just created).
   - Fields: add `email` (string) with their email — used only for your
     own reference, not by the security rules.
3. Open `/admin` and sign in through the common login to access the dashboard.

## 4. Run the app

```bash
flutter run -d chrome -t lib/main.dart
```

(Or build it for web hosting: `flutter build web -t lib/main.dart`.)

Open `/admin` and sign in with the admin email/password from step 3. The normal
entry point opens the Student app for non-admin users. Mobile-password login accepts a 10-digit Indian number
with or without the `91` or `+91` country prefix. An admin account with a
different email must still use that email to sign in. On first admin login, use:

- **"Import MPSC structure"** — seeds all **10 subjects** and **every topic**
  (chapters) idempotently by `slug`. Safe to re-run; does not wipe existing
  PDF/AI summary content on topics that already exist.
Sample and starter-content import actions are no longer available on the
dashboard. Upload authored material through the content management screens.
For onboarding diagnostics, publish MCQs for the student's exam and add one
tag such as `diagnostic:history` or `diagnostic:polity` to each question.
Students can skip the diagnostic when no tagged questions are published;
loading errors are displayed separately.

### Group C crash course

In **Group C Course Upload → Revision Notes**, select **Seed Free Demo
Module** to create the demo module, note and mini test. The action creates
only missing documents and never overwrites admin edits. The mini test contains
original bilingual PYQ-style practice questions, not official past-paper
questions. Admin note and test forms also offer an **isFreeDemo** checkbox;
the existing `isFreePreview` flag remains supported. Signed-in students can
open demo items without starting or purchasing the course.

Demo results are saved to student test attempts and feed the Weakness Tracker.
The Daily Planner is refreshed after submission using the student's profile;
if a target exam is missing or the refresh fails, the saved result remains
available and the student is prompted to update or reopen the planner.
The current Firestore course rules allow signed-in reads: paid-content locks are
client-side and do not provide server-side subscription enforcement.

For a complete mixed-subject paper, open **Content → PYQs → Import year-wise
bilingual PYQ DOCX** (also available in Group C Content Upload). Choose one
DOCX, check or select the exam year, review the Marathi/English text and answer,
and choose a subject for every question before **Confirm & Import**. Subject
suggestions use offline keywords and may be wrong; unrecognized or tied
questions require a manual selection.

Use numbered question blocks (for example `प्र. १.` or `1.`), four options
labelled `(1)`–`(4)` or `A)`–`D)`, and an `उत्तर:` / `Answer:` for each
question or a numbered `Answer Key` at the end. Consecutive numbered Marathi
and English versions of the same question can be combined. Recognized
incomplete questions and conflicting answers are rejected rather than
partially imported. Other layouts may need editing before import.
Images are not supported in this mode; Word equations may lose formatting and
must be checked in the preview. The importer accepts at most 400 questions.

The identity is Group C year plus question number, independent of the selected
subject or filename. Re-importing the same paper updates its questions while
retaining their publication status. A different or edited question at an
already-used year and number is rejected instead of overwriting it; review the
existing PYQ before importing another paper for that year. New questions are
published immediately, as in the existing Group C Word importer.
Marathi and English text is stored in separate fields. Existing bilingual
line-separated PYQs are split for display without rewriting Firestore.

To update existing questions from a separate answer key, choose **PYQ Answer
Key & Explanation (.docx)** in Group C Content Upload. Use numbered
paragraphs such as `Q.१ Ans: B Explanation: ...`, or a Word table with
question number, answer and explanation columns. Review the detected year,
choose Marathi or English, and import. Matching uses the root PYQ document's
year and `questionNumber` or `order`; the result lists unmatched numbers.
Only the explanation and any supplied correct answer index are changed. Images
and equations are not supported in this importer.

In **Group C Course Upload → Content Upload**, select Polity and choose
multiple chapter notes named `P 1.docx`, `P1.docx`, or `Polity 1.docx`
through `P 10.docx`. Review the detected chapter in the preview; select it
manually if the filename is not recognized. Polity MCQ banks named `PM1.docx`,
`PM2.docx`, and so on are numbered sets; choose 25 or 50 questions per test.
Re-uploading the same chapter or set updates its deterministic documents.
Existing separately seeded chapter records and admin-authored titles are not
deleted or renamed; review legacy content if it is still visible.

Group C Content Upload accepts UTF-8 `.md` / `.markdown` notes as well as
`.docx`. DOCX practice questions remain in the note and are also extracted
into quick practice when recognized. Older imports may have omitted text after
the first practice question or inside nested Word content: re-upload the
original file to recover it. In the separate Admin Notes editor, Upload DOCX
adds an attachment only; it does not populate Markdown. Paste the text there,
or use Group C Content Upload for the course importer.

For Geography, names such as `G 1.docx`, `Geo 1.docx`, and
`Geography 1.docx` map to chapters 1–10; `GM1.docx`, `GM2.docx`, and so on
identify MCQ sets. Embedded PNG, JPEG, WebP and GIF images are uploaded to
Firebase Storage and appear inline, including inside scrollable tables; tap an
image in student notes to zoom. On web, image loading can fall back to an HTML
image when cross-origin decoding is blocked. Download URLs must still be valid;
HTML fallback images may not appear in Flutter screenshots.
Unsupported vector drawings and editable charts still generate a warning:
review the preview and use a PDF for those visuals.
Deploy the updated Storage rules before importing images. Identical images
reuse deterministic chapter/index/content-hash paths, so a failed import
cannot overwrite images in the existing note. Changed images use new paths;
old image versions remain in Storage for later administrative review.

For Economics (the **Economy** subject), `E 1.docx`, `Eco 1.docx`, and
`Economics 1.docx` map to chapters 1–10; `EM1.docx`, `EM2.docx`, and so on
identify MCQ sets. The same unsupported-chart warning and PDF limitation apply.

For General Science (the **Science** subject), `S 1.docx`, `Sci 1.docx`, and
`Science 1.docx` map to chapters 1–12; `SM1.docx`, `SM2.docx`, and so on
identify MCQ sets. Common numeric subscript and superscript runs are retained;
other runs use `_(...)` or `^(...)` notation. Office Math equations may lose
structure: review the preview and use a PDF for unsupported diagrams and
equations.

For Current Affairs, `CA 1.docx`, `C 1.docx`, `Current 1.docx`, or
`Module 1.docx` map to modules 1–8. `CAM1.docx` and `CM1.docx` identify the
same MCQ set, and similarly for other set numbers; re-uploading either name
updates the same test documents.

For Maths / Reasoning, `M 1.docx`, `Math 1.docx`, `Maths 1.docx`,
`MR 1.docx`, and `CSAT 1.docx` map to modules 1–8. `MM1.docx` and
`MRM1.docx` identify the same numbered MCQ set. Office Math fractions are
imported as `(numerator)/(denominator)`, with simple roots and scripts retained;
review the preview for other equation structures and unsupported diagrams.
The legacy curriculum retains separate
arithmetic and reasoning subject IDs, with modules 1–5 and 6–8 respectively.

The student course displays the seven Group C subjects and official chapter
and module titles without requiring a starter import. Notes, questions,
tests, videos and pricing come from Firestore. Use the course upload tabs to
manage them and to set free-preview access.

The Mission 24 Jan course uses a flexible 30-day schedule anchored to each
student's enrollment date. Study-day checklists read all ordered chapters
directly from the Group C course in Firestore, split them evenly across their
assigned days, and link to existing printable notes and chapter MCQ/PYQ tests.
The seven-subject notes and MCQ browser remains available independently of the
planner. Subject-test days show published MCQ banks uploaded for that subject
alongside tests assigned to that specific day. Imported banks retain their
free-preview setting; other banks require course enrollment. Bank and
chapter-practice options are shuffled deterministically for display, including
previously uploaded content. Position-dependent choices such as “वरील सर्व”
stay in place; explanations should avoid referring to option letters or
numbers. Saved in-progress bank answers retain their original indices so they
remain valid after this update.

The student-facing ₹99 button currently reports that secure checkout setup is
pending; do not collect payment outside the app or grant enrollment before
trusted payment verification is configured. Enrollment writes are admin-only.

The catalog lives at `crashCourses/group_c/subjects/{subjectId}/chapters/{chapterId}/topics/{topicId}`;
it does not write to the existing `subjects`, `chapters`, MCQ, or RAG
collections. Signed-in students can read this catalog; only allow-listed
admins can write it. Chapter notes are available under Revision Notes. When
the AI video feature is enabled, the subject AppBar's Chapter topics action
opens this separate catalog and its AI classroom entry point.

Rules also authorize the separate `group_c_crash_courses` collection and its
descendants with the same permissions. The app and importer do not read or
write that collection; adding the rule does not move or merge its data. Deploy
the rules to the Firebase project used by the app and sign in before reading.

## 5. Run the shared app

```bash
flutter run -t lib/main.dart
```

Any content added/edited/deleted from the Admin Panel appears in the
student app immediately (no rebuild, no restart) because every screen
subscribes to a live Firestore `Stream`. Students only see documents with
`published == true` (missing field is treated as published for backward
compatibility).

## 6. Content model summary

| Collection | Managed from Admin Panel via | Notes |
|---|---|---|
| `subjects` | Notes → Subjects | `title`/`nameMr`, `nameEn`, `slug`, `order`, `published`, `updatedAt`, optional `imageUrl` |
| `chapters` (topics) | Notes → Subjects → Chapters | `title`/`titleMr`, `slug`, `subjectId`, `published`, `tags`, `thumbnailUrl`, `pdfUrl`, `aiSummary`, `revisionNotes`, `classroomLessonId`, `updatedAt` |
| `notes` | Chapter form + Notes form | PDF attachments (Storage), revision bullets, Markdown, `aiSummary`, `tags`, `published`, linked by `subjectId` + `chapterId` |
| `mcqs` | MCQs | `subjectId` + `chapterId` optional links, `tags`, `published` |
| `pyqs` | PYQs | `subjectId` + `chapterId` optional links, `tags`, `published` |
| `tests` | Tests | Each test document embeds its full question list (Mock Test / CBT) |
| `currentAffairs` | Current Affairs | Title, description, category, date |
| `videos` | Videos | Title + external video link (YouTube/Drive/etc.) — no file upload |
| `liveClasses` | Live Classes (Create/Schedule/Edit/Delete/Recordings) | Title, description, subject, faculty, banner image, schedule (real date/time — powers the student countdown), duration, platform + meeting link, optional recording link, status (`upcoming`/`live`/`completed`). `roomId` is reserved for a future 100ms integration and unused today — see `lib/services/live_class_video_service.dart` |
| `faculty` | Live Classes → Faculty | Name, designation, subject, photo URL, bio — assignable to a live class |
| `liveClassAttendance` | Live Classes → Attendance (read-only view; written by students via the Join screen) | One doc per student-per-class join: `liveClassId`, `uid`, `studentName`, `studentEmail`, `markedAt` |

### Curriculum seed (Firebase paths)

- Seeder: `lib/admin/seed/mpsc_curriculum_seeder.dart`
- Catalog: `lib/data/subject_notes_data.dart` (10 subjects, 144 topics)
- Writes: `subjects/{autoId}` + `chapters/{autoId}` with stable `slug`
- Storage uploads (Admin): `notes/…`, `chapters/thumbnails/…`, `subjects/…`

### How to verify

1. Deploy rules if needed: `firebase deploy --only firestore:rules,storage`
2. Admin → **Import MPSC structure** → snackbar shows `10 विषय` / `144 टॉपिक`
3. Admin → Notes → open **राज्यशास्त्र** → see all polity topics
4. Edit a topic: upload PDF, Generate AI Summary, tags, Publish/Draft, Save
5. Student app → विषयवार नोट्स → same hierarchy; Draft topics hidden
6. Add MCQ/PYQ with `chapterId` pasted from Admin chapter list subtitle

### Live Classes module (student + admin)

- **Student**: Live Classes Home → Upcoming / Live Now / Recorded / My
  Attendance, plus a per-class Join screen with a live countdown (while
  `upcoming`) and one-tap Join (while `live`, opens the meeting link and
  marks attendance) or Watch Recording (once `completed`).
- **Admin**: Live Classes (Create/Schedule/Edit/Delete), Faculty, Attendance
  (pick a class → see who joined), Recordings (quick view of completed
  classes' recording links).
- **No video SDK is integrated yet, by design.** Joining a `live` class
  today just opens `meetingUrl` externally (Zoom/Meet/YouTube Live).
  `lib/services/live_class_video_service.dart` is the single seam where a
  real 100ms-backed provider can be added later — it would resolve
  `LiveClassJoinResult.embeddedRoom` instead of `.externalLink`, and no
  other file (Join screen, cards, admin forms) would need to change.

## 7. Adding more admins later

Repeat step 3 for each additional admin — there is intentionally no
in-app way to grant admin access, to keep privilege escalation impossible
from within either app.
