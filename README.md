# LogTen Assistant

[![CI](https://github.com/RISCfuture/LogTen-Assistant/actions/workflows/ci.yml/badge.svg)](https://github.com/RISCfuture/LogTen-Assistant/actions/workflows/ci.yml)
[![Linters](https://github.com/RISCfuture/LogTen-Assistant/actions/workflows/lint.yml/badge.svg)](https://github.com/RISCfuture/LogTen-Assistant/actions/workflows/lint.yml)
[![Periphery](https://github.com/RISCfuture/LogTen-Assistant/actions/workflows/periphery.yml/badge.svg)](https://github.com/RISCfuture/LogTen-Assistant/actions/workflows/periphery.yml)
[![Platform](https://img.shields.io/badge/platform-macOS-lightgrey.svg)](https://developer.apple.com/)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A Mac app that audits a [LogTen](https://coradine.com) logbook. Each logbook opens in its own
window with two workflows:

- **Audit & Fix** compares entries with each other, with the logbook's smart groups, and with
  what the aircraft recorded (FlySto and ADS-B). You review the proposed fixes, approve some,
  back the logbook up, and apply them through LogTen's import. Each batch is then verified.
- **Violations** lists the flights that break the pilot-currency rules of 14 CFR part 61. It
  only reports; nothing is corrected.

The app reads LogTen's logbook only after you choose its folder, and it only ever reads snapshot
copies, never the live store. It runs outside the App Sandbox so that **Show in LogTen** can
select a flight in LogTen through the Accessibility API, which sandboxed apps can't use to control
other apps.

Documentation, the privacy policy and support are on the
[website](https://riscfuture.github.io/LogTen-Assistant/). The app also ships an Apple Help
book, reached from **Help ▸ LogTen Assistant Help**; see [Help](#help).

## Installing

Download the notarized disk image from the
[latest release](https://github.com/RISCfuture/LogTen-Assistant/releases/latest) and drag
LogTen Assistant to Applications. Or install it with Homebrew:

```sh
brew install --cask riscfuture/tap/logten-assistant
```

The app checks GitHub for newer releases and offers to download them.

## Requirements

- macOS 27 to run; Xcode 27.2 (Swift 6.4) to build.
- LogTen installed in `/Applications`, which provides the Core Data model the reader uses.

## Layout

| Path | Contents |
| --- | --- |
| `LogTen Assistant/` | The SwiftUI app: windows, menus, settings, the Apply sheet and App Intents. |
| `LogTen AssistantUITests/` | UI test flows, with screen objects built on XCUITestKit. |
| `Packages/LogbookKit/` | The logic, as a local Swift package with one module per concern. |

LogbookKit's modules:

| Module | Responsibility |
| --- | --- |
| `LogbookModel` | Value types for records, settings and findings. |
| `LogbookStore` | Finding logbooks, snapshotting them, and reading snapshots with LogTen's model. |
| `Credentials` | Keychain storage for the FlySto token and OpenSky credentials. |
| `Workspace` | The per-logbook database of settings, evidence, decisions and the apply journal. |
| `Regulations` | The eleven part 61 currency checks. |
| `Tracks` | Track samples, event detection and segmentation. |
| `FlightSources` | FlySto (API, CSV export, log upload), adsb.lol and OpenSky. |
| `References` | FAA NASR airports, CIFP approaches, airport time zones and night. |
| `Audit` | Consistency, smart-group, evidence, night, geography and navigation audits. |
| `Review` | Review decisions and their carry-forward between runs. |
| `Corrections` | Proposals, preflight, import packages, writers, verification, backup and the journal. |
| `PilotLookup` | Filling the pilot profile from the FAA airmen database. |
| `AuditWorkflow` | Running a whole audit, the review queues, exports, and planning and delivering fixes. |

Each module has a DocC catalog; build the documentation with
`xcodebuild docbuild -scheme LogbookKit` from `Packages/LogbookKit`. CI builds them and fails
on a warning in LogbookKit's own sources.

## Currency export

`logbook-currency`, a command-line tool in LogbookKit, writes what the pilot still needs for
passenger, instrument, 61.58 and flight-review currency as JSON. It holds only counts and days.
`Scripts/install-currency-export.sh` runs it every hour and saves the file to Dropbox for the
iPhone currency widget. The logbook has to be set up in LogTen Assistant first.

## Building and testing

Use your own DerivedData so parallel builds don't collide:

```sh
swift test --package-path Packages/LogbookKit

xcodebuild -project "LogTen Assistant.xcodeproj" -scheme "LogTen Assistant" \
  -destination 'platform=macOS' \
  -derivedDataPath .build/DerivedData -clonedSourcePackagesDirPath .build/SourcePackages \
  test | xcbeautify

swiftlint lint --strict
```

The package tests build synthetic stores with LogTen's model, and skip those tests when LogTen
isn't installed. No test reads a real logbook or reaches the network.

The UI tests launch debug builds with these arguments:

- `-UITestFixture sample` opens a built-in synthetic logbook instead of a real one.
- `-UITestStubs flysto` answers FlySto syncs with a stubbed log of the sample's Monterey flight,
  and keeps downloads in a temporary folder.

## Shortcuts

The app provides Run Audit, Count Violations and Open Logbook actions to the Shortcuts app and
Siri. Open Logbook opens any logbook in Recents, launching the app if needed. You can also drop a
logbook folder on the window shown when no logbook is open.

## Applying fixes safely

Applying is deliberately hard to do by accident:

- **Preflight.** Approved fixes are checked against a fresh snapshot. Entries that are locked,
  signed, have no flight key or changed since the audit are left out and listed on a manual
  checklist instead.
- **Backup.** Applying needs a fresh copy of the whole logbook folder, made by the app with a
  manifest of SHA-256 hashes, plus your confirmation that you made a LogTen backup too.
- **Pilot batch.** A one-flight pilot batch goes first. Each batch is then verified against a new
  snapshot, and journaled with a compensating batch for Revert Batch.
- **Verified fields.** Corrections change only the fields in the allowlist, which are the ones
  validated against LogTen's import; see [LogTen import validation](docs/LogTenImportValidation.md).
- **Sending to LogTen.** Release builds send approved fixes to LogTen through its import. Settings
  ▸ Advanced can switch to recording the import packages to disk instead. The sample logbook always
  records. Development builds record by default and send only when Settings ▸ Advanced says LogTen
  has a disposable test logbook open.
- **Confirmation.** LogTen asks you to confirm each import it receives.
- **LogTen version.** The import was validated against LogTen Pro 2026.5.0 (build 16709). The Apply
  sheet warns, without blocking, when the installed build differs.

## Data sources

- **FlySto**: add an API token from flysto.net/account/api in Settings ▸ Accounts. Sync fetches
  the logs added since the last sync. You can also import, or drop on the window, a FlySto CSV
  export with a Safari web archive of its flight list.
- **ADS-B**: Audit ▸ Fetch ADS-B Data… streams adsb.lol's daily archives, which are several
  gigabytes each, and keeps only your aircraft's traces. The data is licensed under the ODbL.
- **Retries**: requests to FlySto and OpenSky, and the download of the FAA's approach data, retry
  connection drops, timeouts, HTTP 5xx and a short `Retry-After` up to three times with growing
  delays, so a brief outage doesn't fail a sync. Other errors are reported at once.
- **FAA data**: Audit ▸ Update NASR Data… downloads the current 28-day cycle. For approach
  naming, add the unzipped `FAACIFP18` file in Data Sources.

## Help

The app ships an Apple Help book, `Help/LogTen Assistant.help`, with one task per page.
[`Help/README.md`](Help/README.md) covers how it is laid out, how it is staged into the app and
how to add a page.

## Crash reporting

[Sentry](https://sentry.io) is wired into release builds only; debug builds and test runs
never send events. A release build asks on first launch whether to send crash reports, and
Settings ▸ Privacy changes the answer at any time; nothing is sent, and the SDK is not started,
until you agree. Reports are redacted on the Mac and carry no personal information beyond a
random installation identifier kept in user defaults. Each event is tagged `component: app`, and
failed HTTP requests to FlySto, OpenSky and other services are not reported.

## Releasing

A release is a commit titled "Release X.Y" that advances `MARKETING_VERSION`, beside a
`## X.Y` section in `CHANGELOG.md`, tagged `X.Y` on `main` or on a `release/X.Y` branch for
a hotfix. The tag carries no `v` prefix, because the update checker compares tags against
`CFBundleShortVersionString`.

Pushing the tag runs the Release workflow. It refuses a tag the project's version doesn't
match, archives the app, notarizes it, packages it as a disk image, publishes a GitHub
release with that image and the changelog section as its notes, and asks
[the Homebrew tap](https://github.com/RISCfuture/homebrew-tap) to bump its cask. The build
number is the UTC time of the run, as `YYYYMMDDHHMM`.

Before tagging, run the package tests on a Mac with LogTen installed. About 27 of them build
synthetic LogTen stores and skip themselves on CI, and `swift test` reports a skip as a pass:

```sh
bundle exec fastlane package_tests_with_logten
```

The lane fails if any test was skipped.

To build the same disk image locally:

```sh
bundle exec fastlane download_release
```

Signing credentials come from the private `RISCfuture/certificates` repository via
[fastlane match](https://docs.fastlane.tools/actions/match/). Locally, copy
`fastlane/.env.example` to `fastlane/.env` and fill it in. On CI the same names arrive as
repository secrets: `CERTIFICATES_TOKEN`, `MATCH_PASSWORD`, and `SENTRY_AUTH_TOKEN`, with
`HOMEBREW_TAP_TOKEN` for the cask bump: a fine-grained token limited to
`RISCfuture/homebrew-tap` with Contents read and write.

## Privacy

See the [privacy policy](https://riscfuture.github.io/LogTen-Assistant/privacy.html) for
what the app stores on your Mac and what the data sources above are sent.

## License

LogTen Assistant is licensed under the [MIT License](LICENSE). Its dependencies and data
sources carry their own terms; see [CREDITS.md](CREDITS.md).

LogTen Assistant is not affiliated with, endorsed by, or sponsored by Coradine Aviation
Systems. LogTen and LogTen Pro are trademarks of Coradine Aviation Systems.
