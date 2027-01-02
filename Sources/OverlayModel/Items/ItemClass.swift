// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `ItemClass` is a topic under which items are sorted.
///
/// ## Purpose
///
/// There will be more than a hundred items. Each class is a field of its own in the library, so
/// the user finds them quickly. The order is that in the library.
public enum ItemClass: String, Sendable, CaseIterable {
  /// `speed` is how fast something moves.
  case speed

  /// `distance` is how far it has moved.
  case distance

  /// `height` is how high it is, and how steep.
  case height

  /// `position` is where it is, and how exact that is.
  case position

  /// `direction` is where it goes.
  case direction

  /// `motion` is how it is pushed, turned and tilted.
  case motion

  /// `maps` is where it is on a map or a globe.
  case maps

  /// `time` is clocks and timers.
  case time

  /// `body` is what the body does, such as the heart rate.
  case body

  /// `vehicle` is what a car or a bike does.
  case vehicle

  /// `aircraft` is the instruments of aircraft and drones.
  case aircraft

  /// `water` is diving and sailing.
  case water

  /// `camera` is how the camera was set by itself.
  case camera

  /// `laps` is lap times and sectors.
  case laps

  /// `charts` is values over time or distance.
  case charts

  /// `pictures` is titles, logos and shapes.
  case pictures

  /// `custom` is everything that the app does not know.
  case custom

  /// `name` is what the user calls the class.
  ///
  /// `LocalizedStringResource`. Such as "Speed".
  public var name: LocalizedStringResource {
    switch self {
    case .speed: .classSpeed
    case .distance: .classDistance
    case .height: .classHeight
    case .position: .classPosition
    case .direction: .classDirection
    case .motion: .classMotion
    case .maps: .classMaps
    case .time: .classTime
    case .body: .classBody
    case .vehicle: .classVehicle
    case .aircraft: .classAircraft
    case .water: .classWater
    case .camera: .classCamera
    case .laps: .classLaps
    case .charts: .classCharts
    case .pictures: .classPictures
    case .custom: .classCustom
    }
  }
}
