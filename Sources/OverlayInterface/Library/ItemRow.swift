// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import OverlayModel
import SwiftUI

/// `ItemRow` is an item in the library.
///
/// ## Purpose
///
/// Shows how the item looks, and tells what it shows and in which style. An item without values is
/// pale, so nobody has to guess whether a 0 was measured. It can still be used, because another
/// recording may have values for it.
struct ItemRow: View {
  /// `template` is the item.
  ///
  /// `ItemTemplate`. One of the library.
  private let template: ItemTemplate

  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The picture follows its video.
  private let workspace: ProjectWorkspace

  /// `picture` is how the item looks at the moment.
  ///
  /// `CGImage?`. Hangs on the mouse while the item is dragged. `nil` before it is drawn.
  @State private var picture: CGImage?

  /// `displayScale` is how many pixels a point has.
  ///
  /// `CGFloat`. Of the display that the window is on.
  @Environment(\.displayScale) private var displayScale

  /// `init(_:in:)` creates a row.
  ///
  /// - Parameters:
  ///   - template: `ItemTemplate`. The item.
  ///   - workspace: `ProjectWorkspace`. Holds the project.
  init(_ template: ItemTemplate, in workspace: ProjectWorkspace) {
    self.template = template
    self.workspace = workspace
  }

  /// `isMissing` tells if the recording has no values for the item.
  ///
  /// `Bool`. `false` as long as nobody knows, because the telemetry is still being read.
  var isMissing: Bool {
    guard let telemetry = workspace.shownTelemetry, telemetry.isFinished else { return false }
    return !template.measure.isMeasured(in: telemetry.measured)
  }

  /// `body` is the picture with the name beside it, and a button that adds the item.
  ///
  /// `some View`. All names begin at the same place.
  var body: some View {
    HStack(spacing: 12) {
      ItemPicture(of: template, in: workspace, picture: $picture).frame(width: 130)
      VStack(alignment: .leading) {
        Text(template.measure.name)
        Text(template.style.name).font(.callout).foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Button(.addToVideo, systemImage: "plus") { workspace.add(template) }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }
    .padding(.vertical, 2)
    .opacity(isMissing ? 0.4 : 1)
    .help(isMissing ? Text(.itemNotMeasured) : Text(verbatim: ""))
    .contentShape(.rect)
    .draggable(template) {
      if let picture { Image(decorative: picture, scale: displayScale) }
    }
    .accessibilityElement(children: .combine)
  }
}
