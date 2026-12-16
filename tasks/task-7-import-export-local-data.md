# Task 7: Import and export local data

- [ ] Add an Export data action that opens the system save-location picker and
  saves a portable backup where the user chooses.
- [ ] Add an Import data action that opens the system file picker and accepts
  only FLUX backups.
- [ ] Use one versioned backup format and extension for both directions:
  `.fluxbackup`, containing the app data in a portable structured payload.
- [ ] Include habits and their schedules/reminders/archive state, per-habit
  completion logs, global heatmap data, and relevant app preferences.
- [ ] Protect backup integrity so altered or corrupt files are rejected before
  they can change app data. A local file cannot be made literally uneditable;
  use authenticated protection (for example, a user-held passphrase) and
  document that tampering is detected and rejected.
- [ ] Before importing, clearly warn that all existing local data will be
  replaced and require explicit confirmation. Do not modify current data until
  the backup has been selected, authenticated, fully validated, and confirmed.
- [ ] Make replacement atomic: on invalid input or import failure, retain the
  existing data. After successful replacement, refresh app state and resync
  reminders, respecting notification permissions and platform capacity limits.
- [ ] Show clear success, cancellation, and failure feedback; never report
  success for a partial import.
- [ ] Add focused tests for export/import round-trip, edited/corrupt backup
  rejection, full replacement after confirmation, and preserving existing data
  when import validation fails.
- [ ] Decide the passphrase and key-derivation approach before implementation;
  an unkeyed checksum alone does not prevent or reliably detect deliberate
  modification.
- Status: Planned
