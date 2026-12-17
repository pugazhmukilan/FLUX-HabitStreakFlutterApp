# Task 7: Import and export local data

- [x] Add an Export data action that opens the system save-location picker and
  saves a portable backup where the user chooses.
- [x] Add an Import data action that opens the system file picker and accepts
  only FLUX backups.
- [x] Use one versioned backup format and extension for both directions:
  `.fluxbackup`, containing the app data in a portable structured payload.
- [x] Include habits and their schedules/reminders/archive state, per-habit
  completion logs, global heatmap data, and relevant app preferences.
- [x] Protect backup integrity so altered or corrupt files are rejected before
  they can change app data. A local file cannot be made literally uneditable;
  use authenticated protection (for example, a user-held passphrase) and
  document that tampering is detected and rejected. Implemented with
  passphrase-derived AES-256-GCM and PBKDF2-HMAC-SHA256.
- [x] Before importing, clearly warn that all existing local data will be
  replaced and require explicit confirmation. Do not modify current data until
  the backup has been selected, authenticated, fully validated, and confirmed.
- [x] Make replacement atomic: on invalid input or import failure, retain the
  existing data. After successful replacement, refresh app state and resync
  reminders, respecting notification permissions and platform capacity limits.
- [x] Show clear success, cancellation, and failure feedback; never report
  success for a partial import.
- [x] Add a local date/time suffix to the suggested export filename.
- [x] Show import progress on the Import row and export progress on Export.
- [x] Briefly explain the passphrase and add show/hide controls to both
  passphrase fields, using the app's themed dialog header.
- [x] Make passphrase dialogs keyboard-safe and show authentication failures
  as a specific red notification.
- [x] Use a five-second dismissible floating notification card, styled by
  success/error/neutral status and adapted to light/dark themes.
- [x] Add focused unit tests for backup round-trip, tampering, and wrong
  passphrases. Device-level replacement/rollback verification remains manual.
- [x] Decide the passphrase and key-derivation approach before implementation;
  an unkeyed checksum alone does not prevent or reliably detect deliberate
  modification. Users provide and must retain the passphrase; it is never
  stored by the app.
- Status: Implemented; manual device/file-picker testing remains.
