# The LogTen Assistant Help book

`LogTen Assistant.help` is the Apple Help book the app ships. It is one book, in one language
folder, staged into the app at build time.

```text
LogTen Assistant.help/Contents/
  Info.plist                        book metadata; identifier stamped at build
  Resources/
    help-icon.png                   HPDBookIconPath, reached as ../help-icon.png
    en.lproj/
      index.html                    the landing page and full table of contents
      *.html                        one article per topic
      images/*.webp                 screenshots, each a light and a -dark file
      logten-assistant-help.css
```

## How it gets into the app

The book sits outside every synchronized group on purpose. Xcode has no file type for the `.help`
extension, so a synchronized group descends into the bundle and treats each page as a loose
resource, colliding the book's own `Info.plist` with the target's. Staging it with a script phase
is what keeps the wrapper intact.

That phase is **Build Help Book**, on the app target, and it runs `Scripts/build-help-book.sh`:

```sh
Scripts/build-help-book.sh \
  "Help/LogTen Assistant.help" \
  "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH" \
  codes.tim.LogTenAssistant.help \
  "$DERIVED_FILE_DIR" \
  "LogTen Assistant/Helpers/HelpAnchor.swift"
```

The book is copied into the app's `Contents/Resources`, the copy's `CFBundleIdentifier` is stamped,
and `hiutil` builds the CoreSpotlight search index each localization ships. The app's own
`Info.plist` points at the book through `LogTen Assistant-Info.plist`, which holds
`CFBundleHelpBookFolder` and `CFBundleHelpBookName`; Xcode's generated plist cannot carry them.
The identifier in `CFBundleHelpBookName`, the one passed to the script, and the one in the book's
`Info.plist` are all `codes.tim.LogTenAssistant.help`.

## Writing a page

A new page needs `<meta name="robots" content="index, anchor">` in its `<head>`, plus an
`<a name="…">` on anything `HelpLink(anchor:)` should be able to open. The anchors the interface
asks for are named once in `LogTen Assistant/Helpers/HelpAnchor.swift`, and the build **fails**
when that enum names one the book doesn't define. A misspelled anchor doesn't error at runtime; it
quietly opens the book's first page instead of the topic, so the build is the only place to catch
it.

`hiutil` records one target per page, so an anchor resolves exactly only when it is the page's own
anchor. A second anchor part-way down a page is reachable by an in-page `href="#…"`, but a
`HelpLink` pointing at it lands at the top of the page instead. If the interface needs to land on
a topic, give that topic its own page. Each page's file name, its anchor and its `HelpAnchor` raw
value are the same string.

Menu paths and control labels are written exactly as the app shows them, with `&#9656;` between
menu levels and `<strong>` around every label. Keyboard shortcuts are spelled out in `<kbd>`, as
Apple's guides write them: `Shift-Command-A`, `Option-Command-Comma`. When a menu title, button or
shortcut changes in the app, search the book for the old one, and check
`keyboard-shortcuts.html`.

The book is written for pilots who use LogTen, not for developers. Aviation terms (PIC, ICAO
address, 14 CFR 61.57) need no explanation; software terms (sandbox, SQLite, hashes, journals)
stay out unless a reader has to act on them.

For styling and copy alone, skip the build: the pages are ordinary HTML and
`open "Help/LogTen Assistant.help/Contents/Resources/en.lproj/index.html"` renders them in a
browser. Only anchors, search, and the icon need a real book.

## Reading it the way a user does

The viewer is **Tips.app**. The book can be opened without going through the app at all:

```sh
open "help:openbook=codes.tim.LogTenAssistant.help"
open "help:anchor=applying-fixes%20bookID=codes.tim.LogTenAssistant.help"
```

## When an edit doesn't show up

`helpd` does not read the book out of the app. It copies it into its own group container the first
time it sees it, and serves the copy ever after, under a name keyed on the app's
`CFBundleShortVersionString`. While the marketing version stays put, every rebuild is ignored. An
edit that never shows up, a page stuck without its images, or a Help menu landing on the generic
macOS Tips page all have this cause.

`hiutil -P` does not clear that copy. `Scripts/purge-help-cache.sh` drops both it and helpd's own
registrations:

```sh
Scripts/purge-help-cache.sh
```

Then open the book at its root before clicking any help button. An anchor resolves only once
`helpd` has registered the book, and until it has, every `HelpLink` reports "The selected content
is currently unavailable". Opening the book at its root registers it for a build run from
DerivedData; a copy in `/Applications` registers itself within a minute of the first request.

## Screenshots

Each screenshot is a pair of WebP files in `en.lproj/images`, a light one and a `-dark` one, shown
through a `<picture>` whose `<source>` matches `prefers-color-scheme: dark`. The `<img>` carries
half the image's pixel size as its `width` and `height`, so it is sharp on a Retina display.

They are a build product of the app, regenerated by one lane that also writes the website's
screenshots in `docs/assets/screenshots`:

```sh
bundle exec fastlane screenshots
```

The lane runs the `Screenshots` suite in `LogTen AssistantUITests` on top of the `-UITestFixture sample`
harness, which shows the built-in sample logbook and never touches LogTen's files. The tests pin the
logbook window to 1100 × 700 points, take each shot once per appearance, and attach it to the
result bundle under a slug. `Scripts/export-screenshots.sh` then recovers the captures as sRGB PNGs
(`Scripts/extract-screenshot-attachments.sh`), scales each to the width its page publishes it at and
writes the WebP pairs to both image folders. Its table maps every slug to the file names the Help
pages and the site reference; adding an image means adding a capture to the `Screenshots` suite and a row
to that table. The images are replaced only once every one in the table has been written.

Run it on a Mac with a 2× main display, the multicolour accent colour, and Reduce Transparency,
Increase Contrast and Reduce Motion off. The suite skips itself otherwise, and the lane fails
rather than report a skip as success. It refuses to run on CI, whose virtual display is not 2×.
Nothing else triggers it: an ordinary UI test run skips the class, which runs only when the lane
passes `TEST_RUNNER_CAPTURE_SCREENSHOTS=1`.

Commit the regenerated images with the article changes. When a screen the book shows changes, rerun
the lane rather than retaking one image.
