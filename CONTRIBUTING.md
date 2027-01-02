# Contributing

Thank you for wanting to help. Pull requests are welcome, from beginners too.

The rules are strict, because the app should be fast, safe and easy to look after. Nobody gets everything right the first time, so ask if something is unclear. You will get help.

> **QuickOverlay is a pre-release.** It is built one phase at a time. The plan and this guide will change along the way.

## Before you begin

| You want to | Do this |
|---|---|
| Report a fault | [Open an issue](https://github.com/aredigg/QuickOverlay/issues/new/choose), and choose the form for faults. See [below](#report-a-fault). |
| Suggest an idea | Look in the [work list](Todo.md) first. It may be planned already. If not, open an issue with the form for ideas. |
| Ask a question | Open a blank issue |
| Correct something small | Send a [pull request](#pull-requests) at once |
| Add or change something larger | Open an issue first, so that nobody works in vain |

**Never share recordings, tracks or pictures that show where you live.** Everything you send here is public, and these files contain positions.

The [plan](Implementation.md) explains how the app is built.

### Report a fault

A fault can be corrected much sooner if others can see it for themselves. The form asks for this:

- **What you did**, step by step.
- **What happened, and what you expected instead.** Copy the text of an error message, if there was one.
- **Versions** of QuickOverlay and macOS, and the model of your Mac.
- **Camera or type of file**, if the fault has to do with one. Do not attach the file. If it is needed, we find a way to make a similar one without your places.

## Get the code

There are two branches. Neither of them holds an app that can be used yet.

| Branch | Holds | Updated |
|---|---|---|
| `production` | The state after the last finished phase. All checks pass. GitHub shows this branch first. From version 1.0.0, it holds the latest release. | When a phase is finished |
| `development` | The daily work, for developers only. It can be incomplete or faulty at any time. | When an item in the [work list](Todo.md) is finished |

All changes start from `development`. You need a Mac with macOS 27 and Xcode 27, or newer. You do not need a developer account, other programs or packages.

1. Install Apple's Metal Toolchain. You only need to do this once:

   ```sh
   xcodebuild -downloadComponent MetalToolchain
   ```

2. Download the project:

   ```sh
   git clone --branch development https://github.com/aredigg/QuickOverlay.git
   ```

3. Open `QuickOverlay.xcodeproj` in Xcode.
4. Select the **QuickOverlay** scheme and choose **Product > Run**.

## Rules

| Rule | In practice |
|---|---|
| Only the newest | Swift 6.4 and macOS 27, or newer. No code for older systems. |
| Only Apple's frameworks | No packages, scripts or libraries from others |
| Tests first | Write the test, see it fail, then write the code. Every test says which fault it catches. |
| Everything is documented | Also private code and tests. See [Code format](#code-format). |
| No comments inside code | Make the code clearer, or explain it in the documentation above |
| No shortcuts | No silenced warnings, forced unwraps, `try!` or `@unchecked Sendable` |
| Clear errors | Every error says what happened, why, and what can be done |
| Ready for translation | No text for the user stands in the code. See [Texts](#texts). |
| Replaceable | Objects receive files, the internet and the time through protocols, so that tests can replace them |
| Fast | The faster solution is chosen, even if it is harder. Show your measurement. |
| Only what is needed | Code that nothing uses is removed |
| Respect other licences | Never copy from projects under the GPL or without a licence. For Garmin's FIT format, [special rules](Implementation.md#233-the-fit-format) apply. |
| Nothing private | No real recordings, places or personal details in the project |

The complete list is in [the plan](Implementation.md#2-rules-that-always-apply).

## Code format

Every class, actor, struct, enum, protocol, method, property, enum case and type alias is documented. The text stands above the declaration.

A finished file looks like this:

```swift
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `SpeedUnit` is a unit that a speed can be shown in.
///
/// ## Purpose
///
/// Keeps every conversion factor for speed in one place, so that all items show the same number.
public enum SpeedUnit: String, Sendable, CaseIterable {
  /// `kilometersPerHour` shows speed in km/h.
  case kilometersPerHour

  /// `knots` shows speed in nautical miles per hour.
  case knots

  /// `factor` is the number that turns meters per second into this unit.
  ///
  /// `Double`. Always greater than zero.
  public var factor: Double {
    switch self {
    case .kilometersPerHour: 3.6
    case .knots: 3600.0 / 1852.0
    }
  }

  /// `convert(_:limit:)` turns a measured speed into this unit and caps it.
  ///
  /// - Parameters:
  ///   - speed: `Double`. The measured speed in meters per second.
  ///   - limit: `Double`. The highest value to return, in this unit.
  /// - Returns: `Double`. The speed in this unit, never above `limit`.
  public func convert(_ speed: Double, limit: Double) -> Double {
    min(speed * factor, limit)
  }
}
```

A test states the fault that it catches:

```swift
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import OverlayFoundation

/// `SpeedUnitTests` guards the conversion that every speed item depends on.
@Suite struct SpeedUnitTests {
  /// `knotsUseTheNauticalMile()` fails if knots are calculated from the land mile.
  @Test func knotsUseTheNauticalMile() {
    #expect(abs(SpeedUnit.knots.convert(10, limit: 100) - 19.438) < 0.001)
  }
}
```

`#expect` and `#require` never stand inside a closure. Swift 6.4 can then run the wrong code without a message, and a test passes although it should fail. Check the value after the closure instead, or call a function that stands inside the test.

| Part | Rule |
|---|---|
| First sentence | Starts with the name of the item, then says what it is or does |
| Purpose | Required for every type: why it exists, so that it is easy to judge if it is still needed. Test suites say what they guard instead. |
| Parameters | Each one on its own line with type, meaning, unit and allowed values |
| Returns | Type, meaning, unit, and special results such as `nil` |
| Throws | Each error and when it happens. Not needed for tests, because every error makes them fail. |
| Values in an enum case | With names: as parameters. A single value without a name: like a property. |
| Properties | Type, meaning and unit |
| Methods that take time or change something | Say so |
| Spelling | American in names and documentation, as in Apple's frameworks: `color`, `center`, `meters` |

Metal code follows the same rules. A function is named with one underscore for each parameter, as in `` `ringDistance(_:_:)` ``, and the type is written as in the code, such as `` `constant Ring *`. `` Stages are marked with attributes, such as `[[fragment]]`.

These are not allowed: comments inside code, commented-out code, notes about later work, and documentation that only repeats the name. The only exceptions are the licence notice and the tools version line in `Package.swift`.

Apple's formatter takes care of spaces and line breaks:

```sh
xcrun swift-format format --in-place --recursive App Sources Tests Package.swift
```

### Texts

The app is written in English first. More languages follow, so everything that the user reads stands in the file `Localizable.xcstrings` of its module. Open it in Xcode to add a text:

1. Give it a name such as `openMedia`. Code uses the text as `.openMedia`, for example in `Button(.openMedia)`. If the name is wrong, the code does not compile.
2. Write the English text. A value in it gets a name too: `%1$(count)lld videos` becomes `.videosFound(count: 3)`.
3. Write a comment for translators. They do not see the app, so say where the text stands, and what its values are.

Names that are the same in every language are written as `Text(verbatim: "QuickOverlay")`.

The Finder shows what kinds of files the app can open. Their names stand in `App/Info.plist` in English. For translators, each of them is also in `App/InfoPlist.xcstrings`, under exactly this English name. The name of the app stands there as well, because Xcode would add it otherwise.

## Checks

Run these in the folder of the project. All of them must pass.

```sh
xcrun swift-format lint --strict --recursive App Sources Tests Package.swift
swift run ProjectChecks
MTL_DEBUG_LAYER=1 MTL_SHADER_VALIDATION=1 MTL_SHADER_VALIDATION_ABORT_ON_FAULT=1 \
  swift test --explicit-target-dependency-import-check error
xcodebuild -scheme QuickOverlay -destination 'platform=macOS' -xcconfig Strict.xcconfig test
swift build --target OverlayInterface --triple arm64-apple-ios27.0 --sdk "$(xcrun --sdk iphoneos --show-sdk-path)"
swift test -c release --filter SpeedTests
```

| Command | Checks |
|---|---|
| 1 | Format, naming and documentation, with Apple's formatter |
| 2 | Our own rules, with a [small program](Sources/ProjectChecks/ProjectChecks.docc/ProjectChecks.md) that finds what Apple's tools miss |
| 3 | All shared code. The settings in front turn on Metal's own checks, which end the test at any wrong use of the graphics processor. The option at the end stops modules that use one they may not use. |
| 4 | The finished app, including the sandbox. Warnings in Metal code become errors, which only this command can do. |
| 5 | That the shared code builds for iPhone |
| 6 | The speed of everything that must be fast. Close other programs first. The goals are meant for an Apple M4, so say so if your Mac is slower. |

### Pictures

Some tests compare what the app draws with the pictures in [Tests/PictureTests/References](Tests/PictureTests/References). A person has approved each of these. If you change how something looks, the tests fail, and you have to decide if the new look is right.

1. Draw the new pictures. The folder stays empty if nothing has changed.

   ```sh
   pictures=$(mktemp -d)
   swift test --filter PictureTests --attachments-path "$pictures"
   open "$pictures"
   ```

2. Look at both files of each picture that has changed. For example, `dials.png` is the new picture, and `dials changes.png` marks everything in it that is different.
3. If the new one is right, move it into the folder with the references. Put it into the same commit as the code, and tell in the pull request what has become better. GitHub shows the old and the new picture beside each other.

Colors may differ by 1% without a report. An update of macOS can change the letters a little. If a picture is different although you have not changed how anything looks, leave the reference as it is, and write in the pull request which version of macOS you have.

## Pull requests

1. Start your branch from `development`, and send the pull request to `development`.
2. Keep to one topic. Small pull requests are quicker to review.
3. Say what you changed, why, and how you tested it. GitHub shows a short template for this.
4. Update the documents that your change affects.

Every line is reviewed. Questions and requests for changes are normal, and they are about the code, never about you. If a pull request is not accepted, you will be told why.

When you send a pull request, you confirm that you may share the work, and that it is published under the [Mozilla Public License 2.0](LICENSE) like the rest of the project.
