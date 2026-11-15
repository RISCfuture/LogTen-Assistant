# Changelog

Release notes for LogTen Assistant. The version headings are what
`Scripts/release-notes.sh` reads, and what the Release workflow attaches to a
GitHub release — so a heading is `## <version>`, matching the tag exactly.

## 1.0

### New

- Audit a LogTen logbook in its own window per logbook. The app reads only
  snapshot copies of the logbook, never the live store.
- Audit & Fix compares entries with each other, with the logbook's smart groups,
  and with what the aircraft recorded, then proposes fixes for you to review and
  approve.
- Violations lists the flights that break the pilot-currency rules of 14 CFR
  part 61. It only reports; nothing is corrected.
- Sync flight logs from FlySto with an API token, or import a FlySto CSV export.
- Fetch ADS-B traces for your aircraft from adsb.lol, and OpenSky as a further
  source.
- Update FAA airport and approach data from the current 28-day cycle.
- Send approved fixes to LogTen through its import, after a preflight check, a verified backup
  of the logbook folder and a one-flight pilot batch. LogTen asks you to confirm each import.
  Each batch is verified afterwards, journaled in Applied History and can be reverted. Settings
  can record the import packages to files instead of sending them.
- Mark a finding **Fix in LogTen** to change the entry yourself; it's the primary action
  when no automatic fix is offered. Apply Fixes ends with a list of these, grouped by flight,
  with Show in LogTen buttons, your notes, the values for fixes LogTen can't import, and Check
  Again, which audits the logbook again and marks each finding cleared or still flagged.
- Keep a note to yourself on any finding; it's shown again when you fix the entry.
- Decide several findings at once with Mark to Fix, which marks each for correction when
  LogTen Assistant can correct it and to fix in LogTen when it can't. The inspector says how the
  selection would be fixed. The decision buttons toggle: once marked or kept, they read Mark as
  Unreviewed.
- Export findings, with your decisions and notes, as a CSV spreadsheet.
- Warn, without blocking, when the installed LogTen build differs from the one the import was
  validated against (LogTen Pro 2026.5.0, build 16709).
- Choose whether to send redacted crash reports with Sentry: the app asks on first launch and
  Settings ▸ Privacy changes the answer at any time. Nothing is sent until you agree.
- Open a flight elsewhere from the inspector's Links section: select it in LogTen (with the
  Accessibility permission, since LogTen has no API for opening a flight), open its FlySto logs,
  or its ADS-B track on adsb.lol.
- Run outside the App Sandbox, which blocks the Accessibility API that Show in LogTen uses. The
  first launch copies workspaces, FAA data, caches and settings from the old sandbox container.
- Open a logbook from Shortcuts and Siri, or by dropping its folder on the window shown when no
  logbook is open. Run Audit and Count Violations can target a chosen logbook.
- Retry FlySto, OpenSky and FAA approach-data requests after dropped connections, timeouts,
  server errors and short rate limits.
- Refuse to read a workspace saved by a newer version of the app, and explain it, instead of
  risking damage.
- Troubleshooting page in Help, and clearer messages for failures when reading, applying and
  verifying.
- Fill in the pilot profile from the FAA airmen database.
- Check for new versions of the app from GitHub.
