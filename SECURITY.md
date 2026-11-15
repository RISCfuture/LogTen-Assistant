# Security policy

## Supported versions

Security fixes go into the latest release. Update through the app or from the
[releases page](https://github.com/RISCfuture/LogTen-Assistant/releases/latest).

## Reporting a vulnerability

Please report a vulnerability privately rather than in a public issue. Use GitHub's
[private vulnerability reporting](https://github.com/RISCfuture/LogTen-Assistant/security/advisories/new)
for this repository.

Include the app version, your macOS version and the steps to reproduce. Please don't attach a
logbook or a FlySto token; describe the data instead.

You can expect an acknowledgement within a week. A fix ships in a new release, and the report is
credited in the changelog unless you ask otherwise.

## Scope

The app reads LogTen logbooks only through snapshot copies, and writes corrections only through
LogTen's import after a verified backup. Reports about either path, about how the app stores the
FlySto token and OpenSky credentials in the keychain, or about how it uses the Accessibility API
to select flights in LogTen are in scope. Vulnerabilities in LogTen itself belong with
[Coradine](https://coradine.com).
