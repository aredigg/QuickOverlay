// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing

@testable import QuickOverlay

/// `MenuTests` guards that every command can be found and does something.
///
/// The tests run inside the finished app, so they also see the commands that macOS adds.
@MainActor @Suite struct MenuTests {
  /// `commands(in:)` collects every command that can be used.
  ///
  /// - Parameter menu: `NSMenu?`. The menu to look through, with everything inside.
  /// - Returns: `[NSMenuItem]`. The commands that can be seen, and hidden ones whose keys work.
  private func commands(in menu: NSMenu?) -> [NSMenuItem] {
    (menu?.items ?? [])
      .filter { !$0.isSeparatorItem && (!$0.isHidden || $0.allowsKeyEquivalentWhenHidden) }
      .flatMap { $0.hasSubmenu ? commands(in: $0.submenu) : [$0] }
  }

  /// `everyCommandKeepsItsKeys()` fails if two commands have the same keys.
  ///
  /// macOS then takes them away from one of the two, without a word. It can also choose another key
  /// for a command, if the usual one is hard to reach on this keyboard.
  @Test func everyCommandKeepsItsKeys() {
    let shown = commands(in: NSApplication.shared.mainMenu)
    let lost = commands(in: MenuBar().main).filter { command in
      !command.keyEquivalent.isEmpty
        && !shown.contains {
          $0.action == command.action && !$0.keyEquivalent.isEmpty
            && $0.representedObject as? AnyHashable == command.representedObject as? AnyHashable
        }
    }
    #expect(lost.map(\.title) == [])
  }

  /// `everyCommandDoesSomething()` fails if a command is always dimmed, because nothing in the app
  /// knows it.
  @Test func everyCommandDoesSomething() throws {
    let projects = TestProjects()
    let document = try projects.openNew()
    let application = NSApplication.shared
    let all = [
      document, document.windowForSheet, NSDocumentController.shared, application,
      application.delegate as? NSObject, NSTextView(),
    ]
    let dimmed = commands(in: application.mainMenu).filter { command in
      !all.contains { $0?.responds(to: command.action) == true }
    }
    #expect(dimmed.map(\.title) == [])
  }

  /// `idleCommandsAreDimmed()` fails if a command can be chosen although macOS knows that there is
  /// nothing to do.
  @Test func idleCommandsAreDimmed() throws {
    let projects = TestProjects()
    let revert = NSMenuItem()
    revert.action = #selector(NSDocument.revertToSaved(_:))
    #expect(try !projects.openNew().validateUserInterfaceItem(revert))
  }

  /// `theUsualKeysAreKnown(_:_:)` fails if keys that people use in every Mac app do nothing here.
  ///
  /// - Parameters:
  ///   - key: `String`. The key.
  ///   - modifiers: `NSEvent.ModifierFlags`. The keys to hold down with it.
  @Test(
    arguments: ["n", "o", "s", "w", "q", "h", "m", "z", "x", "c", "v", "a", "?", "1", "2", "3"].map
    {
      ($0, .command)
    }
      + ["z", "s"].map { ($0, [.command, .shift]) }
      + [("h", [.command, .option]), ("f", [.command, .control]), ("s", [.command, .control])]
      + [TestKey.space, .j, .k, .l, .left, .right, .home, .end].map { ($0.text, []) }
      as [(String, NSEvent.ModifierFlags)])
  func theUsualKeysAreKnown(_ key: String, _ modifiers: NSEvent.ModifierFlags) {
    let known = commands(in: NSApplication.shared.mainMenu).contains { command in
      command.keyEquivalent == key && command.keyEquivalentModifierMask == modifiers
    }
    #expect(known)
  }
}
