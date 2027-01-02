// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing

@testable import OverlayInterface

/// `FontListTests` guards that fonts can be tried one after another with the keyboard.
@MainActor @Suite(.serialized) struct FontListTests {
  /// `arrowKeysTryFonts(from:)` fails if the arrow keys do not choose the font above or below the
  /// one that is used, or if the list does not show this one when it is opened.
  ///
  /// The first key goes down, and the second one up. If the selected items have different fonts,
  /// none is marked, so the first key chooses the font at the top, which is that of macOS.
  ///
  /// - Parameter chosen: `String?`. The font that is used. `nil` if the items differ.
  /// - Throws: `any Error`. If the list does not appear, or if macOS cannot press a key.
  @Test(.timeLimit(.minutes(1)), arguments: ["Futura", nil] as [String?])
  func arrowKeysTryFonts(from chosen: String?) async throws {
    let choice = Choice(chosen)
    let window = NSWindow(contentViewController: NSHostingController(rootView: choice))
    window.isReleasedWhenClosed = false
    window.orderBack(nil)
    defer { window.close() }
    while (window.contentView?.fontTable?.numberOfRows ?? 0) < 20 {
      try await Task.sleep(for: .milliseconds(1))
    }
    let table = try #require(window.contentView?.fontTable)
    window.makeFirstResponder(table)
    while chosen != nil, !table.visibleRect.intersects(table.rect(ofRow: table.selectedRow)) {
      try await Task.sleep(for: .milliseconds(1))
    }
    let row = table.selectedRow
    #expect((row == -1) == (chosen == nil))
    window.sendEvent(try TestClick(in: window).event(for: .down, isHeld: false))
    while choice.record.fonts.isEmpty { try await Task.sleep(for: .milliseconds(1)) }
    #expect(table.selectedRow == row + 1)
    guard chosen != nil else {
      #expect(choice.record.fonts == [nil])
      return
    }
    window.sendEvent(try TestClick(in: window).event(for: .up, isHeld: false))
    while choice.record.fonts.count < 2 { try await Task.sleep(for: .milliseconds(1)) }
    #expect(choice.record.fonts.last == chosen && choice.record.fonts.first != chosen)
  }

  /// `Choice` is the list with somebody who remembers what was chosen.
  ///
  /// ## Purpose
  ///
  /// The list does not keep the font by itself. The items do that in the app.
  private struct Choice: View {
    /// `record` is what has been chosen.
    ///
    /// `Record`. Begins empty.
    let record = Record()

    /// `chosen` is the font that is used now.
    ///
    /// `String?`. Changes with each choice.
    @State private var chosen: String?

    /// `init(_:)` begins with a font.
    ///
    /// - Parameter chosen: `String?`. The font. `nil` if the items differ.
    init(_ chosen: String?) {
      _chosen = State(initialValue: chosen)
    }

    /// `body` is the list.
    ///
    /// `some View`. The same as in the panel.
    var body: some View {
      FontList(chosen: chosen) {
        record.fonts.append($0)
        chosen = $0 ?? ""
      }
    }
  }

  /// `Record` holds the choices.
  ///
  /// ## Purpose
  ///
  /// Is shared between the view and the test.
  @MainActor private final class Record {
    /// `fonts` are the choices in their order.
    ///
    /// `[String?]`. `nil` for the font of macOS.
    var fonts: [String?] = []

    /// `init()` begins without any choice.
    init() {}

    /// `deinit` has nothing to do.
    deinit {}
  }
}

extension NSView {
  /// `fontTable` is the first table in the view.
  ///
  /// `NSTableView?`. `nil` as long as the list is not there.
  fileprivate var fontTable: NSTableView? {
    self as? NSTableView ?? subviews.lazy.compactMap(\.fontTable).first
  }
}
