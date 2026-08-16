# CRM Telecaller Auto-Dialer — Project State

## What actually existed before this session
The uploaded export contained the original spec (pasted as the first message)
and a second, assistant message of ~600 characters: one sentence saying it
would research Android telephony/Play Store policy before designing anything,
followed by six tool-call placeholders whose results were not captured in the
export. **No architecture decision, no code, no schema, and no UI existed.**
This session is Phase 1, task 1 — not a resume of prior implementation.

## Android & Google Play Policy (researched this session, current as of Aug 2026)
- Google Play treats `READ_CALL_LOG`, `READ_PHONE_STATE` (for call state),
  `PROCESS_OUTGOING_CALLS`, and `ANSWER_PHONE_CALLS` as **restricted
  permissions**. To be granted them, an app must be the user's registered
  default Phone or Assistant handler, or qualify for a narrow declared
  exception — not just claim a legitimate use case.
- Becoming the default Phone handler is a heavy, invasive commitment (you must
  then implement full call-handling UI, emergency-call support, etc.) and is
  disproportionate to — and against the spirit of — a "user-controlled
  assisted dialer" that this spec explicitly asks for (section 20).
- **Decision: do not pursue default-dialer status or call-log/call-state
  permissions.** Place calls via `ACTION_CALL` (or `ACTION_DIAL` as a
  no-permission fallback) using a `tel:` URI. This needs only `CALL_PHONE`,
  which is a normal (non-restricted) permission.
- Consequence: the app **cannot programmatically detect "call ended"** the
  compliant way. UX alternative (matches spec section 6's intent without
  violating policy): after `ACTION_CALL` returns, the app resumes to the
  foreground automatically when the phone call screen closes (standard
  Android activity lifecycle — `onResume`) and immediately shows the
  post-call outcome screen with a running call-timer already started from
  dial-time. The agent taps an outcome to end timing and record the result.
  This is the "closest compliant alternative" the spec asks for when full
  automation isn't available — flagged explicitly, not silently implemented
  as if it were full call-state detection.
- Contacts: not requesting broad `READ_CONTACTS` — all contact data enters via
  file import, so it's out of scope for this permission entirely.

## Architecture decisions (this session)
- **Frontend:** Flutter (per spec's preferred options; chosen over React
  Native for first-class `sqflite` + `file_picker` + Android intent support).
- **Local DB:** `sqflite` (raw SQL), not `drift`/`moor`. Drift needs
  `build_runner` codegen, and this sandbox has no Flutter SDK to run it or to
  compile-check any of this code — everything below is un-compiled source,
  reviewed by hand, not verified by `flutter analyze`/`flutter test`. Get a
  real Flutter environment to build and run it; sqflite avoids adding a
  codegen step to that first setup.
- **Calling:** `url_launcher` with `tel:` URIs, per the policy decision above.
- **Backend/sync/auth:** not started — see "Not yet implemented."

## Phase 1 status

### Completed (real code, in this delivery)
- Project scaffold (`pubspec.yaml`, Android manifest with policy-justified
  permissions only).
- `lib/utils/phone_normalizer.dart` — Indian number normalization
  (`9876543210` / `+919876543210` / `09876543210` / spaced forms → same
  10-digit key), validation codes for empty/short/long/bad-start-digit/
  non-numeric/international. Logic verified via a standalone Python port
  and test cases (can't run the actual Dart file without a Flutter SDK).
- `lib/services/file_import_service.dart` — CSV parsing (`csv` package) and
  XLS/XLSX parsing (`excel` package), normalized to a common `ParsedSheet`.
- `lib/services/column_mapper.dart` — keyword-based auto-suggested column
  mapping (name/phone/email/company/etc.), always shown to the user for
  confirmation, never applied silently.
- `lib/services/contact_import_pipeline.dart` — applies the confirmed
  mapping, normalizes phones, flags invalid numbers with a reason, detects
  in-batch and cross-batch duplicates by normalized number.
- `lib/database/app_database.dart` — sqflite schema for `outreach_lists` and
  `contacts` (indexed on list id, phone, and (list id, call_status) for the
  performance requirement) and `dnc_numbers`. Batched inserts for the
  10k-contact target.
- `lib/screens/import_screen.dart` + `home_screen.dart` — a real, wired
  3-step flow: pick file → confirm column mapping → validate & save → summary
  (total/valid/invalid/duplicate counts), and a home screen listing saved
  outreach lists read live from the DB. No placeholder buttons — every
  control in this flow does the thing it says.

### Partially completed
- Column mapping only auto-detects the fields listed in spec section 4; it
  doesn't yet persist a "remembered mapping" per file source.
- International numbers are detected and flagged (`unsupportedCountryCode`)
  but not normalized/dialable yet — spec's worked examples are India-only, so
  this was scoped to Indian numbers first.

### Not yet implemented (do not assume otherwise)
- Authentication / login-signup (spec section 17 puts this in Phase 1, but no
  backend has been chosen or built yet — needs a decision: Supabase Auth vs.
  self-hosted, and whether Phase 1 can ship local-only with auth deferred to
  Phase 5's multi-agent work).
- Calling session engine (queue, delay countdown, pause/skip/stop, the
  post-call outcome screen) — Phase 2, next task.
- Outcomes, tags, notes, follow-ups, DNC UI (DNC *table* exists; no UI/logic
  uses it yet) — Phase 3.
- Reports/analytics/export/search — Phase 4.
- Multi-agent, assignment, admin, subscriptions — Phase 5.
- `call_sessions`, `call_records`, `follow_ups`, `tags`, `audit_logs`,
  `retry_rules`, `settings` tables — intentionally not created yet; adding
  them now with no logic behind them would be schema theater. They get added
  in the Phase 2/3 tasks that actually use them.
- Session-recovery ("Resume previous session?"), offline sync status,
  retry-rule engine — all Phase 2/3+, not started.

## Next engineering task
Phase 2, task 1: the calling-session engine —
`call_sessions`/`call_records` schema, the list→start/end-position→queue
setup screen, the `CALLING SESSION` / `CALL IN PROGRESS` / `CALL ENDED`
screens from spec section 16, wired to the `ACTION_CALL` + resume-triggered
outcome flow decided above, with the configurable post-call delay countdown.

## How to actually build this
This sandbox cannot run Flutter. To continue:
```
flutter pub get
flutter run   # or flutter build apk
```
on a machine with the Flutter SDK installed, then report any compile errors
back — sqflite/csv/excel API surfaces are correct as of the versions pinned
in pubspec.yaml, but this hasn't been through `flutter analyze`.
