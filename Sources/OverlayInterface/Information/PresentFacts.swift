// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Telemetry
import simd

/// `PresentFacts` is what the user can read about the picture that is seen.
///
/// ## Purpose
///
/// Turns everything that was measured at one moment into words, apart from the view, so that it can
/// be tested.
struct PresentFacts {
  /// `measured` is what was measured around the moment.
  ///
  /// `[MeasurementKind: MeasurementValues]`. In standard units.
  private let measured: [MeasurementKind: MeasurementValues]

  /// `moment` is when the picture is seen.
  ///
  /// `SourceTime`. On the timeline of the readings.
  private let moment: SourceTime

  /// `zone` decides what a clock shows.
  ///
  /// `TimeZone`. That of this Mac, except in tests.
  private let zone: TimeZone

  /// `writer` turns numbers into words.
  ///
  /// `FactWriter`. In the way of the user.
  private let writer: FactWriter

  /// `init(_:at:locale:zone:)` prepares the facts about a picture.
  ///
  /// - Parameters:
  ///   - measured: `[MeasurementKind: MeasurementValues]`. What was measured around the moment.
  ///   - moment: `VideoTime`. When the picture is seen.
  ///   - locale: `Locale`. Decides how numbers are written.
  ///   - zone: `TimeZone`. Decides what a clock shows.
  init(
    _ measured: [MeasurementKind: MeasurementValues], at moment: VideoTime,
    locale: Locale = .current, zone: TimeZone = .current
  ) {
    self.measured = measured
    self.moment = SourceTime(moment)
    self.zone = zone
    writer = FactWriter(locale: locale)
  }

  /// `facts(about:)` tells what each of some measurements was.
  ///
  /// - Parameter kinds: `[MeasurementKind]`. What the recording has, in any order.
  /// - Returns: `[Fact]`. One for each, always in the same order. A dash stands where nothing was
  ///   measured, so that the lines do not jump while a video is played.
  func facts(about kinds: [MeasurementKind]) -> [Fact] {
    let wanted = Set(kinds)
    return MeasurementKind.allCases.filter(wanted.contains).map { kind in
      Fact(
        name: String(localized: kind.name),
        value: measured[kind].flatMap { text(for: $0, of: kind) } ?? "–", note: note(for: kind))
    }
  }

  /// `note(for:)` tells what several numbers mean.
  ///
  /// - Parameter kind: `MeasurementKind`. What was measured.
  /// - Returns: `String?`. `nil` if there is only one number.
  private func note(for kind: MeasurementKind) -> String? {
    switch kind {
    case .acceleration, .gravity: String(localized: .axesOfDirection)
    case .rotation, .cameraOrientation, .pictureOrientation: String(localized: .axesOfTurn)
    case .colorGains: String(localized: .redGreenBlue)
    default: nil
    }
  }

  /// `text(for:of:)` writes what was measured.
  ///
  /// - Parameters:
  ///   - values: `MeasurementValues`. The readings around the moment.
  ///   - kind: `MeasurementKind`. What was measured.
  /// - Returns: `String?`. `nil` if nothing was measured at this moment.
  private func text(for values: MeasurementValues, of kind: MeasurementKind) -> String? {
    switch values {
    case .numbers(let series):
      return series.value(at: moment).flatMap { text($0, of: kind) }
    case .places(let series):
      return series.value(at: moment).map { place in
        [place.latitude, place.longitude].map { writer.number($0, decimals: 5) + "°" }
          .joined(separator: " · ")
      }
    case .dates(let series):
      return series.value(at: moment).map { writer.clock($0, in: zone) }
    case .vectors(let series):
      return series.value(at: moment).flatMap { text($0, of: kind) }
    case .orientations(let series):
      return series.value(at: moment).flatMap { orientation in
        let turn = orientation.rotation.real < 0 ? -orientation.rotation : orientation.rotation
        return text(turn.imag == .zero ? .zero : turn.axis * turn.angle, of: kind)
      }
    case .fixes(let series):
      return series.reading(at: moment).map { String(localized: name(of: $0)) }
    case .states(let series):
      return series.reading(at: moment).map { String(localized: $0 ? .yes : .no) }
    case .faces(let series):
      return series.reading(at: moment).map { writer.number($0.count) }
    case .scenes(let series):
      return series.reading(at: moment)?.max { $0.value < $1.value }
        .map { String(localized: name(of: $0.key)) }
    case .hues(let series):
      return series.reading(at: moment).map { hues in
        hues.map { writer.number($0.angle * 180 / .pi, decimals: 0) + "°" }
          .joined(separator: " · ")
      }
    }
  }

  /// `text(_:of:)` writes a number.
  ///
  /// - Parameters:
  ///   - value: `Double`. In the standard unit.
  ///   - kind: `MeasurementKind`. What was measured.
  /// - Returns: `String?`. With as many decimals as can be read and trusted.
  private func text(_ value: Double, of kind: MeasurementKind) -> String? {
    if kind == .sensitivity { return writer.code(value.rounded()) }
    let decimals =
      switch kind {
      case .height, .ellipsoidHeight, .groundSpeed, .spaceSpeed, .dilution, .sensorTemperature,
        .soundLevel, .soundPeak:
        1
      default: 0
      }
    return kind.quantity.flatMap { writer.text(value, $0, decimals: decimals) }
  }

  /// `text(_:of:)` writes three numbers.
  ///
  /// - Parameters:
  ///   - values: `SIMD3<Double>`. In the standard unit.
  ///   - kind: `MeasurementKind`. What was measured.
  /// - Returns: `String?`. With the unit behind the last one.
  private func text(_ values: SIMD3<Double>, of kind: MeasurementKind) -> String? {
    let (quantity, decimals): (Quantity, Int) =
      switch kind {
      case .acceleration: (.acceleration, 2)
      case .rotation: (.rotationSpeed, 0)
      case .cameraOrientation, .pictureOrientation: (.angle, 0)
      default: (.number, 2)
      }
    return writer.text([values.x, values.y, values.z], quantity, decimals: decimals)
  }

  /// `name(of:)` is what the user calls a kind of position.
  ///
  /// - Parameter fix: `SatelliteFix`. What the receiver knew.
  /// - Returns: `LocalizedStringResource`. A few words.
  private func name(of fix: SatelliteFix) -> LocalizedStringResource {
    switch fix {
    case .none: .fixNone
    case .flat: .fixFlat
    case .full: .fixFull
    }
  }

  /// `name(of:)` is what the user calls a surrounding.
  ///
  /// - Parameter scene: `Scene`. What the camera thinks it sees.
  /// - Returns: `LocalizedStringResource`. One word.
  private func name(of scene: Scene) -> LocalizedStringResource {
    switch scene {
    case .snow: .sceneSnow
    case .urban: .sceneUrban
    case .indoor: .sceneIndoor
    case .water: .sceneWater
    case .vegetation: .sceneVegetation
    case .beach: .sceneBeach
    }
  }
}
