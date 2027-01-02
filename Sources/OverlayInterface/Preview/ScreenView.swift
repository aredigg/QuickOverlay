// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MediaPipeline
import OverlayModel
import OverlayRendering
import SwiftUI

/// `ScreenView` shows the pictures of a recording as large as possible.
///
/// ## Purpose
///
/// Everything is drawn in exactly the pixels that the display has here. Otherwise the letters of an
/// overlay would be blurred.
struct ScreenView: View {
  /// `clip` is the recording.
  ///
  /// `OpenClip`. It is told how large its pictures are.
  private let clip: OpenClip

  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. Its items can be changed here.
  private let workspace: ProjectWorkspace

  /// `scale` is how many pixels of the display are next to each other in a point.
  ///
  /// `CGFloat`. 2 on most Macs. Changes when the window is moved to another display.
  @Environment(\.displayScale) private var scale

  /// `init(_:in:)` creates the view.
  ///
  /// - Parameters:
  ///   - clip: `OpenClip`. The recording.
  ///   - workspace: `ProjectWorkspace`. Holds the project.
  init(_ clip: OpenClip, in workspace: ProjectWorkspace) {
    (self.clip, self.workspace) = (clip, workspace)
  }

  /// `body` is the video in the middle of a black area.
  ///
  /// `some View`. Fills the space it is given.
  var body: some View {
    GeometryReader { space in
      let (width, height) = (Int(space.size.width * scale), Int(space.size.height * scale))
      let size = PictureSize(width: width, height: height).map(clip.size.fitted)
      LayerView(layer: clip.screen.layer)
        .frame(width: points(size?.width), height: points(size?.height))
        .overlay {
          ItemCanvas(
            in: workspace, space: clip.size.space,
            unit: points(size?.width) / clip.size.space.x)
        }
        .dropDestination(for: ItemTemplate.self) { templates, session in
          let unit = points(size?.width) / clip.size.space.x
          let place = SIMD2(session.location.x, session.location.y) / unit
          for template in templates { workspace.add(template, at: place, in: clip.size.space) }
        }
        .offset(
          x: points(size.map { (width - $0.width) / 2 }),
          y: points(size.map { (height - $0.height) / 2 })
        )
        .onChange(of: size, initial: true) { clip.screen.resize(to: size) }
    }
    .background(.black, ignoresSafeAreaEdges: [])
    .accessibilityElement()
    .accessibilityLabel(Text(verbatim: clip.name))
    .accessibilityAddTraits(.isImage)
  }

  /// `points(_:)` turns pixels into points.
  ///
  /// - Parameter pixels: `Int?`. The number of pixels. `nil` if there is no place for the video.
  /// - Returns: `CGFloat`. The same length for SwiftUI.
  private func points(_ pixels: Int?) -> CGFloat {
    CGFloat(pixels ?? 0) / scale
  }
}
