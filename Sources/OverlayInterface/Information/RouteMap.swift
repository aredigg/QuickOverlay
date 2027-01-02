// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import TelemetryAnalysis

/// `RouteMap` shows where a recording was made, if the user wants that.
///
/// ## Purpose
///
/// A map from the internet tells its maker where somebody has been. So nothing is loaded before the
/// user has read this and agreed, and they can change their mind at any time.
struct RouteMap: View {
  /// `line` is the route.
  ///
  /// `RouteLine`. Of the recording that is seen.
  private let line: RouteLine

  /// `isAllowed` tells whether the user has agreed.
  ///
  /// `Bool`. The app remembers it for all projects. Nobody has agreed at first.
  @AppStorage("isAppleMapAllowed") private var isAllowed = false

  /// `hasPictures` tells if the map consists of pictures from above.
  ///
  /// `Bool`. The app remembers it for all projects.
  @AppStorage("hasAppleMapPictures") private var hasPictures = false

  /// `init(of:)` creates the view.
  ///
  /// - Parameter line: `RouteLine`. The route.
  init(of line: RouteLine) {
    self.line = line
  }

  /// `body` is the map, or the question before it.
  ///
  /// `some View`. The buttons are below.
  var body: some View {
    if isAllowed {
      AppleMap(of: line, hasPictures: hasPictures)
        .frame(height: 220)
        .clipShape(.rect(cornerRadius: 8))
        .id(line)
      HStack {
        Toggle(.satellitePictures, isOn: $hasPictures)
        Spacer()
        Button(.hideMap) { isAllowed = false }
      }
    } else {
      Text(.mapQuestion).font(.callout).foregroundStyle(.secondary)
      Button(.showMap) { isAllowed = true }
    }
  }
}
