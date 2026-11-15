fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## Mac

### mac screenshots

```sh
[bundle exec] fastlane mac screenshots
```

Regenerate the Help book's and the site's screenshots from the UI test harness

### mac download_release

```sh
[bundle exec] fastlane mac download_release
```

Build, notarize, and package the app as a disk image

### mac package_tests_with_logten

```sh
[bundle exec] fastlane mac package_tests_with_logten
```

Run the LogbookKit tests against an installed LogTen, failing if any test is skipped

### mac ci_next_build_number

```sh
[bundle exec] fastlane mac ci_next_build_number
```

Resolve the next build number and write it where CI can read it

### mac ci_verify_release

```sh
[bundle exec] fastlane mac ci_verify_release
```

Refuse to start a release that names the wrong version, sits off main, or lacks notes (CI)

### mac ci_release

```sh
[bundle exec] fastlane mac ci_release
```

Archive the app and ship it (CI)

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
