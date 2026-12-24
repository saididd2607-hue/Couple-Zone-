# Couple Zone

Private, bilingual (English / Kiswahili) relationship app for couples. Flutter + Supabase.

> **Status of this delivery:** the database, security policies and 321-activity / 157-game content were
> executed and tested against real PostgreSQL 16 (`tools/run_sql_tests.sh`). The Flutter/Dart code and Android
> project were written **without access to a Flutter SDK**, so they have not been compiled. Expect to
> fix a few small compile/analyzer messages on the first `flutter analyze`. APK/AAB files must be built with
> `tools/build_android.sh` or the GitHub Actions workflow (see "Build").

## 1. Supabase setup
1. Create a project at supabase.com.
2. SQL editor: run `supabase/migrations/20260101000000_couple_zone_schema.sql`, then `20260101000100_harden_function_privileges.sql`.
3. Then run `supabase/seed/01_categories_activities.sql` and `supabase/seed/02_games.sql`.
4. Authentication > URL Configuration: add redirect URL `io.supabase.couplezone://login-callback/`.
   Authentication > Providers > Email: keep "Confirm email" ON.
5. Optional Google sign-in: enable the Google provider, then build with `"GOOGLE_AUTH": "true"`.
6. Sign up in the app, then edit the e-mail in `supabase/seed/make_admin.sql` and run it to become admin.
7. Only the **anon** key goes into the app. Never put the service-role key in the app or in git.

This is a new schema, separate from the tables of the existing Couple Zone website.

## 2. Run
```
cp env.example.json env.json      # fill SUPABASE_URL and SUPABASE_ANON_KEY
flutter pub get
flutter run --dart-define-from-file=env.json
```
Launcher icon and splash are already generated in `android/app/src/main/res`
(sources in `assets/icon`; regenerate with `dart run flutter_launcher_icons` / `dart run flutter_native_splash:create`).

## 3. Build
`tools/build_android.sh` produces `dist/couple-zone-debug.apk`, `dist/couple-zone-release.apk`, `dist/couple-zone-release.aab`.
Or push to GitHub and run the **Build Android** workflow (secrets: `SUPABASE_URL`, `SUPABASE_ANON_KEY`;
optional signing: `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_PASSWORD`, `KEY_ALIAS`).

### Signing
`android/upload-keystore.jks` + `android/key.properties` were generated for you (alias `couplezone`).
**Back both up somewhere safe and never commit them** (already in `.gitignore`). If lost you cannot update the Play Store app.
For Play App Signing, upload the AAB; this key is the upload key. Replace it with your own if you prefer.

## 4. Security model
- All couple/invite/join/leave operations are `SECURITY DEFINER` RPCs; clients cannot insert into couples, members, invites or notifications.
- RLS on every table; anon role has no access. Memories/avatars storage is private with per-couple/user paths.
- Invite codes are single-use, expire in 7 days, and guesses are throttled (15 per hour).
- Partner game answers stay hidden until you answered the same round.
- Admin = row in `app_admins` (set only via SQL). Admin screens are also enforced by RLS.
- `delete_my_account()` is provided for Play Store account-deletion policy (Settings > Delete account).

## 5. Maintaining content
- Edit `tools/content/*.txt` (pipe-separated: title_en | title_sw | desc_en | desc_sw | instr_en | instr_sw | minutes | difficulty),
  run `python3 tools/build_content.py`, then re-run the seed SQL. It is idempotent (stable ids).
- Small changes: Profile > Admin panel (edit translations, add activities, categories, upload illustrations, handle reports).
- Add UI text in `lib/core/strings.dart` (both languages) and run `python3 tools/check_strings.py`.

## 6. Tests
- `tools/run_sql_tests.sh`: schema + RLS + invitation + storage-policy tests on a local PostgreSQL.
- `flutter test`: validators, content parsing, translation coverage.

## 7. Known limits
- Partner alerts while the app is closed need push (Firebase Cloud Messaging); currently they arrive while the app is open, and daily prompts are scheduled locally.
- Invitations are shared as an 8-character code (no deep-link handler).
- Google Fonts are downloaded at runtime; bundle the fonts in `assets/` for fully offline typography.
- Illustrations are generated gradient art per category unless an admin uploads an image.

## Email verification by code (OTP)
The app asks for the code from the confirmation e-mail. In Supabase: Authentication > Email Templates > **Confirm signup**,
add the token to the template (keep the link if you like):
```html
<h2>Confirm your email address</h2>
<p>Your verification code is:</p>
<h1 style="letter-spacing:6px">{{ .Token }}</h1>
<p>Or follow this link: <a href="{{ .ConfirmationURL }}">Confirm email address</a></p>
```
Supabase's built-in mailer is heavily rate limited; for real users configure custom SMTP (Authentication > SMTP Settings).

## Activity photos

Each activity shows a square rounded thumbnail (`activities.image_path`).
- Bucket: `activity-images` (public read, admin write, 1 MB limit). Migration: `supabase/migrations/20260101000200_activity_images.sql`.
- `image_path = 'activity-images/<file>'` is read from that bucket; any other value is a legacy path in `illustrations`. If a photo is missing or fails to load, the app falls back to the category image, then to the generated gradient art.
- One photo at a time: Admin panel → Activities → edit → upload.
- All at once: name files after the slug (`communication-01.jpg`, see `tools/activity_manifest.csv`) and run `python3 tools/import_activity_images.py ./photos --apply` (admin login, anon key only).
