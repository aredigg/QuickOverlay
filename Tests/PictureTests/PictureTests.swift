// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import OverlayModel
import OverlayRendering
import TestSupport
import Testing

/// `PictureTests` guards how everything looks.
///
/// Other tests check rules, for example that no text is cut off. If something looks good can only
/// be judged by a person. These tests compare with pictures that a person has approved.
@Suite(.usesFonts) struct PictureTests {
  /// `gaugesLookAsApproved(sheet:)` fails if a gauge looks different from the approved picture, or
  /// if there is none yet.
  ///
  /// The new picture and one that marks all changes are attached to the result. CONTRIBUTING.md
  /// explains how to look at them, and how to approve the new one.
  ///
  /// - Parameter sheet: `GaugeSheet`. What the picture shows.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: GaugeSheet.allCases) func gaugesLookAsApproved(sheet: GaugeSheet) async throws {
    let size = try #require(PictureSize(width: 1920, height: 1080))
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let new = try SavedPicture(
      await renderer.picture(
        of: sheet.list(with: Typesetter()), size: size, encoding: .encoded(.sRGB, .premultiplied)))
    let name = sheet.rawValue
    guard let approved = try SavedPicture(named: name) else {
      Attachment.record(try new.image, named: name + ".png")
      Issue.record("There is no approved picture of \(name) yet.")
      return
    }
    let changes = new.changes(since: approved)
    guard changes.count > 0 else { return }
    Attachment.record(try new.image, named: name + ".png")
    Attachment.record(try changes.picture.image, named: name + " changes.png")
    let share = Int(100 * changes.largest)
    Issue.record("\(changes.count) pixels of \(name) have changed, by up to \(share) %.")
  }
}
