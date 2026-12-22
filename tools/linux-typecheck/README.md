# Type-checking on Linux

SwiftUI, UIKit and Apple's other frameworks exist only on Apple's systems, so a Linux machine cannot build this app. This
folder gets part of the way: it compiles the real source with a real Swift 6.2.3 compiler against hand-written stand-ins
for those frameworks, and runs the unit tests that do not need a phone. A pass here is not a build. **A change is
uncompiled until a CI run has passed.**

## What a pass means

- The app's own files agree with each other: names, argument labels, types, access, missing cases, and which code may run
  off the main actor. Those are most of the mistakes an edit makes.
- It covers the app in Debug, Release and `BRUUT_LOG_ONLY`, and the widgets, each with its own concurrency settings from
  `ios/project.yml`.
- About 1,500 unit tests run and pass: history, programs, progression, units, words and rules.

## What it does not mean

- **Apple's API is not checked.** The stand-ins in `stubs/` were written by hand from how the app uses it. A call that is
  wrong in the same way as its stand-in passes here and fails in Xcode, and so can a missing `Sendable`, a wrong
  availability or a changed signature.
- Nothing is drawn. Layout, fonts, colours, animation, haptics, VoiceOver and pictures cannot be seen or tested.
- An expression that is too slow for Xcode's type checker may be fine here.
- The Watch app and the UI tests are not compiled at all, and the unit tests only as Debug.
- `prep.py` rewrites a few things in a copy of the source, because Linux has no compiler support for them: `@Entry`,
  `#Preview`, `#selector`, `@objc` and bridging to Core Foundation types. Those lines are not checked as written.

## Commands

It needs x86-64 Linux (made and used on Ubuntu 24.04), Python 3, clang, and about 4 GB of disk.

```bash
tools/linux-typecheck/run.sh swift                 # once: fetch the compiler, about 1 GB
tools/linux-typecheck/run.sh stubs                 # once, and after editing a stand-in: seconds
tools/linux-typecheck/run.sh check                 # app and widgets: about 5 minutes
tools/linux-typecheck/run.sh test                  # all unit tests: about 10 minutes
tools/linux-typecheck/run.sh test WeightUnitTests  # one or more suites, after the same build
```

`check` prints each error with its path in the repository and ends with an error status if there are any. `test` prints
how many passed and lists each new failure; each suite's log is in `results/` of the work folder.

Everything it makes goes in `~/.cache/bruut-linux-typecheck`, or the folder in `BRUUT_TYPECHECK_DIR`. Nothing is written
to the repository.

## The compiler

`run.sh swift` takes it from the official Docker image `library/swift:6.2.3-noble`: it asks Docker Hub for the image's
list of layers and unpacks `usr/` from the largest one. Docker itself is not needed. If you already have Swift 6.2.3 for
Linux, for example the tarball from swift.org, set `SWIFT_ROOT` to the folder that holds `usr/bin/swiftc` and skip this
step.

## Tests that fail here

`known-failures.txt` lists 14, each with its reason. They read the built app, draw or measure something, or use a folder or
type that the stand-ins do not have. Such a failure says nothing about the app. `ExplanationV13BTests` has no tests outside
the simulator. Any other failure is worth reading.

## When something new is missing

An error such as "cannot find type" or "has no member" about something of Apple's usually means that the stand-in is
missing, not that the app is wrong. Look up the declaration in Apple's documentation, isolation and `Sendable` included,
and add it to the file in `stubs/` named after its framework. SwiftUI is split over `SwiftUI1.swift` to `SwiftUI5.swift`. Do
not loosen a stand-in to make an error go away: that is the one thing that makes a pass worth less.

| File | What it is |
|---|---|
| `run.sh` | The commands |
| `prep.py` | Makes the copy of the source that is compiled |
| `stubs/` | The stand-ins, one module per framework |
| `runner/Main.swift` | Starts Swift Testing |
| `results.py`, `known-failures.txt` | Add up the test logs |
