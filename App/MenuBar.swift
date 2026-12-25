// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit

/// `MenuBar` holds the commands of the app.
///
/// ## Purpose
///
/// Everything that the app can do is in the menu bar, so that it can be found, and be done with the
/// keyboard. macOS adds some commands of its own.
@MainActor struct MenuBar {
  /// `main` holds all menus.
  ///
  /// `NSMenu`. One entry for each menu, from left to right.
  let main = NSMenu()

  /// `services` is the menu with functions of other apps.
  ///
  /// `NSMenu`. Empty. macOS fills it.
  private let services = NSMenu(title: String(localized: .services))

  /// `windows` is the menu that lists all windows.
  ///
  /// `NSMenu`. macOS adds a line for each window.
  private let windows = NSMenu(title: String(localized: .windowMenu))

  /// `help` is the menu with the guide.
  ///
  /// `NSMenu`. macOS adds a field that finds commands.
  private let help = NSMenu(title: String(localized: .helpMenu))

  /// `init()` makes all menus, without showing them.
  init() {
    let app = NSMenu()
    app.add(.about, #selector(AppDelegate.showAbout(_:)))
    app.addItem(.separator())
    app.add(services)
    app.addItem(.separator())
    app.add(.hide, #selector(NSApplication.hide(_:)), "h")
    app.add(
      .hideOthers, #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
    app.add(.showAll, #selector(NSApplication.unhideAllApplications(_:)))
    app.addItem(.separator())
    app.add(.quit, #selector(NSApplication.terminate(_:)), "q")

    let file = NSMenu(title: String(localized: .fileMenu))
    file.add(.newProject, #selector(NSDocumentController.newDocument(_:)), "n")
    file.addItem(.separator())
    file.add(.addVideos, #selector(ProjectDocument.addVideos(_:)), "i")
    file.addItem(.separator())
    file.add(.close, #selector(NSWindow.performClose(_:)), "w")

    let edit = NSMenu(title: String(localized: .editMenu))
    edit.add(.undo, Selector(("undo:")), "z")
    edit.add(.redo, Selector(("redo:")), "z", [.command, .shift])
    edit.addItem(.separator())
    edit.add(.cut, #selector(NSText.cut(_:)), "x")
    edit.add(.copy, #selector(NSText.copy(_:)), "c")
    edit.add(.paste, #selector(NSText.paste(_:)), "v")
    edit.add(.delete, #selector(NSText.delete(_:)))
    edit.add(.selectAll, #selector(NSText.selectAll(_:)), "a")

    let view = NSMenu(title: String(localized: .viewMenu))
    view.add(
      .enterFullScreen, #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])

    windows.add(.minimize, #selector(NSWindow.performMiniaturize(_:)), "m")
    windows.add(.zoom, #selector(NSWindow.performZoom(_:)))
    windows.addItem(.separator())
    windows.add(.bringAllToFront, #selector(NSApplication.arrangeInFront(_:)))

    help.add(.guide, #selector(AppDelegate.showGuide(_:)), "?")

    for menu in [app, file, edit, view, windows, help] { main.add(menu) }
  }

  /// `install(in:)` shows the menus.
  ///
  /// - Parameter application: `NSApplication`. The app. It is told which menus it may extend.
  func install(in application: NSApplication) {
    application.servicesMenu = services
    application.windowsMenu = windows
    application.helpMenu = help
    application.mainMenu = main
  }
}

extension NSMenu {
  /// `add(_:_:_:_:)` puts a command at the end of the menu.
  ///
  /// - Parameters:
  ///   - title: `LocalizedStringResource`. What the user reads.
  ///   - action: `Selector`. What happens. The first object that knows it is asked, beginning with
  ///     the window that is in front. The command is dimmed if there is none.
  ///   - key: `String`. The key for it, or nothing.
  ///   - modifiers: `NSEvent.ModifierFlags`. The keys to hold down with it.
  func add(
    _ title: LocalizedStringResource, _ action: Selector, _ key: String = "",
    _ modifiers: NSEvent.ModifierFlags = .command
  ) {
    let item = addItem(withTitle: String(localized: title), action: action, keyEquivalent: key)
    item.keyEquivalentModifierMask = modifiers
  }

  /// `add(_:)` puts a menu inside this one, at the end.
  ///
  /// - Parameter menu: `NSMenu`. The menu. Its title is shown.
  func add(_ menu: NSMenu) {
    addItem(withTitle: menu.title, action: nil, keyEquivalent: "").submenu = menu
  }
}
