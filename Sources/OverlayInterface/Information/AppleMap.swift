// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MapKit
import OverlayFoundation
import SwiftUI
import TelemetryAnalysis

/// `AppleMap` shows a route on a map from Apple.
///
/// ## Purpose
///
/// This is the only place where the app uses maps from Apple. They cannot be exported, because
/// their license does not allow it. They come from the internet without ``WebClient``, so this view
/// must not be created before the user has agreed.
struct AppleMap: View {
  /// `line` is the route.
  ///
  /// `RouteLine`. The map shows all of it at first.
  private let line: RouteLine

  /// `hasPictures` tells if the map consists of pictures from above.
  ///
  /// `Bool`. Otherwise it is drawn.
  private let hasPictures: Bool

  /// `init(of:hasPictures:)` creates the map.
  ///
  /// - Parameters:
  ///   - line: `RouteLine`. The route.
  ///   - hasPictures: `Bool`. If `true`, the map consists of pictures from above.
  init(of line: RouteLine, hasPictures: Bool) {
    self.line = line
    self.hasPictures = hasPictures
  }

  /// `body` is the map with the route, and a mark at its start.
  ///
  /// `some View`. Can be moved and zoomed.
  var body: some View {
    Map {
      ForEach(line.pieces.indices, id: \.self) { index in
        MapPolyline(coordinates: line.pieces[index].map(place)).stroke(.orange, lineWidth: 3)
      }
      if let start = line.pieces.first?.first {
        Marker(String(localized: .start), systemImage: "flag.fill", coordinate: place(start))
          .tint(.orange)
      }
    }
    .mapStyle(hasPictures ? .hybrid : .standard)
    .mapControls { MapScaleView() }
  }

  /// `place(_:)` turns a place into the form that Apple uses.
  ///
  /// - Parameter coordinate: `Coordinate`. The place.
  /// - Returns: `CLLocationCoordinate2D`. The same place.
  private func place(_ coordinate: Coordinate) -> CLLocationCoordinate2D {
    CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude)
  }
}
