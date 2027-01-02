// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import OverlayFoundation
public import Telemetry
import TelemetryAnalysis
import simd

/// `ItemMeasure` is a single number that can be shown on a video.
///
/// ## Purpose
///
/// A camera measures several things at once, such as the push in three directions. A gauge shows
/// one number. This knows where the number comes from, what it is called, its unit, how far its
/// scale reaches, and how often it can change. The name is stored in projects, so it must never
/// change.
public enum ItemMeasure: String, Codable, Sendable, CaseIterable {
  /// `speed` is the speed along the ground, as a speedometer shows it.
  case speed

  /// `speedInSpace` is the speed in all directions, also up and down.
  case speedInSpace

  /// `height` is how high it is.
  case height

  /// `dilution` is how badly the satellites are spread over the sky.
  case dilution

  /// `forwardAcceleration` is how strongly it is pushed forward.
  case forwardAcceleration

  /// `sideAcceleration` is how strongly it is pushed to the right.
  case sideAcceleration

  /// `upAcceleration` is how strongly it is pushed up. It is 1 while nothing moves.
  case upAcceleration

  /// `totalAcceleration` is how strongly it is pushed in all directions together.
  case totalAcceleration

  /// `rotation` is how fast it turns.
  case rotation

  /// `sensitivity` is how much the camera amplifies the light.
  case sensitivity

  /// `exposureTime` is how long each picture is exposed.
  case exposureTime

  /// `colorTemperature` is the color of the light.
  case colorTemperature

  /// `brightness` is how bright the picture is.
  case brightness

  /// `soundLevel` is how loud it is.
  case soundLevel

  /// `cameraTemperature` is how warm the camera is inside.
  case cameraTemperature

  /// `name` is what the user calls it, in the library and on the video.
  ///
  /// `LocalizedStringResource`. Short, because a gauge is small.
  public var name: LocalizedStringResource {
    switch self {
    case .speed: .speed
    case .speedInSpace: .itemSpeedInSpace
    case .height: .itemHeight
    case .dilution: .itemDilution
    case .forwardAcceleration: .itemForwardAcceleration
    case .sideAcceleration: .itemSideAcceleration
    case .upAcceleration: .itemUpAcceleration
    case .totalAcceleration: .itemTotalAcceleration
    case .rotation: .itemRotation
    case .sensitivity: .itemSensitivity
    case .exposureTime: .itemExposureTime
    case .colorTemperature: .itemColorTemperature
    case .brightness: .itemBrightness
    case .soundLevel: .itemSoundLevel
    case .cameraTemperature: .itemCameraTemperature
    }
  }

  /// `itemClass` is the topic.
  ///
  /// `ItemClass`. Under which the library shows it.
  public var itemClass: ItemClass {
    switch self {
    case .speed, .speedInSpace: .speed
    case .height: .height
    case .dilution: .position
    case .forwardAcceleration, .sideAcceleration, .upAcceleration, .totalAcceleration, .rotation:
      .motion
    case .sensitivity, .exposureTime, .colorTemperature, .brightness, .soundLevel,
      .cameraTemperature:
      .camera
    }
  }

  /// `sources` are the measurements from which the number can be taken.
  ///
  /// `[MeasurementKind]`. The best one first.
  public var sources: [MeasurementKind] {
    switch self {
    case .speed: [.groundSpeed, .spaceSpeed]
    case .speedInSpace: [.spaceSpeed]
    case .height: [.height, .ellipsoidHeight]
    case .dilution: [.dilution]
    case .forwardAcceleration, .sideAcceleration, .upAcceleration, .totalAcceleration:
      [.acceleration]
    case .rotation: [.rotation]
    case .sensitivity: [.sensitivity]
    case .exposureTime: [.exposureTime]
    case .colorTemperature: [.colorTemperature]
    case .brightness: [.brightness]
    case .soundLevel: [.soundLevel]
    case .cameraTemperature: [.sensorTemperature]
    }
  }

  /// `changesPerSecond` is how often the number changes on the video.
  ///
  /// `Int`. So that it can be read. Needles and bars move with every picture.
  public var changesPerSecond: Int { 4 }

  /// `decimals` is how exact the number is written.
  ///
  /// `Int`. As many as can be trusted.
  private var decimals: Int {
    switch self {
    case .forwardAcceleration, .sideAcceleration, .upAcceleration, .totalAcceleration, .dilution:
      1
    default: 0
    }
  }

  /// `values(in:)` finds the number in what was measured.
  ///
  /// - Parameter measured: `[MeasurementKind: MeasurementValues]`. What was measured.
  /// - Returns: `SampleSeries<Double>?`. In standard units. `nil` if none of ``sources`` is there.
  public func values(
    in measured: [MeasurementKind: MeasurementValues]
  ) -> SampleSeries<Double>? {
    switch sources.lazy.compactMap({ measured[$0] }).first {
    case .numbers(let series): series
    case .vectors(let series):
      SampleSeries(times: series.times, values: series.values.map(number))
    default: nil
    }
  }

  /// `isMeasured(in:)` tells if there is anything to show.
  ///
  /// A receiver that never found a satellite has written values too, but they are all missing.
  ///
  /// - Parameter measured: `[MeasurementKind: MeasurementValues]`. What was measured.
  /// - Returns: `Bool`. `true` if there is at least one value.
  public func isMeasured(in measured: [MeasurementKind: MeasurementValues]) -> Bool {
    switch sources.lazy.compactMap({ measured[$0] }).first {
    case .numbers(let series): series.values.contains { !$0.isNaN }
    case .vectors(let series): series.values.contains { !number(in: $0).isNaN }
    default: false
    }
  }

  /// `number(in:)` takes one number out of three.
  ///
  /// - Parameter vector: `SIMD3<Double>`. Up, right and forward.
  /// - Returns: `Double`. One of them, or the length of all together.
  private func number(in vector: SIMD3<Double>) -> Double {
    switch self {
    case .upAcceleration: vector.x
    case .sideAcceleration: vector.y
    case .forwardAcceleration: vector.z
    default: simd_length(vector)
    }
  }

  /// `quantity` is what kind of value it is.
  ///
  /// `Quantity`. Decides which units are possible.
  private var quantity: Quantity { sources[0].quantity ?? .number }

  /// `units` are all units that it can be shown in.
  ///
  /// `[MeasurementUnit]`. The metric ones come first. Never empty.
  public var units: [MeasurementUnit] { quantity.units }

  /// `unit(for:in:)` is what the value is shown in.
  ///
  /// - Parameters:
  ///   - settings: `ItemSettings`. What the user has decided. A unit that cannot show this value
  ///     does not count.
  ///   - locale: `Locale`. Decides if the user has not.
  /// - Returns: `MeasurementUnit`. One of ``units``.
  public func unit(for settings: ItemSettings, in locale: Locale) -> MeasurementUnit {
    settings.unit.flatMap { units.contains($0) ? $0 : nil } ?? quantity.preferredUnit(for: locale)
  }

  /// `subject(for:in:settings:locale:)` tells a gauge what to write, and how far its scale reaches.
  ///
  /// The scale suits the whole recording, so it never changes while a video is played.
  ///
  /// - Parameters:
  ///   - values: `SampleSeries<Double>?`. The result of ``values(in:)``.
  ///   - measured: `[MeasurementKind: MeasurementValues]`. What was measured. With
  ///     ``MeasurementKind/dilution``, mistakes in a speed are found better.
  ///   - settings: `ItemSettings`. What the user has decided.
  ///   - locale: `Locale`. Decides about units, and how numbers are written.
  /// - Returns: `GaugeSubject`. With a scale that fits nothing special if there are no values.
  func subject(
    for values: SampleSeries<Double>?, in measured: [MeasurementKind: MeasurementValues],
    settings: ItemSettings = ItemSettings(), locale: Locale
  ) -> GaugeSubject {
    var name = name
    name.locale = locale
    let unit = unit(for: settings, in: locale)
    var dilution: SampleSeries<Double>?
    if case .numbers(let series)? = measured[.dilution] { dilution = series }
    let scale =
      settings.limits.map { GaugeScale(between: $0, in: unit) }
      ?? scale(for: values, dilution: dilution, in: unit)
    return GaugeSubject(
      settings.title ?? String(localized: name), unit: unit,
      decimals: settings.decimals ?? decimals, scale: scale, locale: locale)
  }

  /// `scale(for:dilution:in:)` finds a scale for everything that was measured.
  ///
  /// One of a thousand readings at each end does not count, because sensors make mistakes.
  ///
  /// - Parameters:
  ///   - values: `SampleSeries<Double>?`. What was measured, in standard units.
  ///   - dilution: `SampleSeries<Double>?`. How badly the satellites were placed.
  ///   - unit: `MeasurementUnit`. The unit on the scale.
  /// - Returns: `GaugeScale`. With round numbers.
  private func scale(
    for values: SampleSeries<Double>?, dilution: SampleSeries<Double>?, in unit: MeasurementUnit
  ) -> GaugeScale {
    if itemClass == .speed {
      let peak = values.map { CrediblePeak(of: $0, dilution: dilution).value } ?? 0
      return GaugeScale(upTo: unit.value(fromStandard: peak))
    }
    let found = values.flatMap { Distribution($0.values) }
    let ends = [0.001, 0.999].compactMap { found?.quantile($0) }.map(unit.value(fromStandard:))
    let (lowest, highest) = (ends.min() ?? 0, ends.max() ?? 0)
    return switch self {
    case .brightness: GaugeScale(covering: 0...100, atLeast: 100)
    case .forwardAcceleration, .sideAcceleration:
      GaugeScale(covering: -max(-lowest, highest, 1)...max(-lowest, highest, 1), atLeast: 2)
    case .height, .colorTemperature, .soundLevel, .cameraTemperature:
      GaugeScale(covering: lowest...highest, atLeast: 10)
    default: GaugeScale(covering: min(lowest, 0)...max(highest, 0), atLeast: 2)
    }
  }

  /// `limits(in:settings:locale:)` are the ends of the scale.
  ///
  /// - Parameters:
  ///   - measured: `[MeasurementKind: MeasurementValues]`. What was measured in the recording.
  ///   - settings: `ItemSettings`. What the user has decided.
  ///   - locale: `Locale`. Decides about the unit if the user has not.
  /// - Returns: `ItemSettings.Limits?`. Those that are seen, rounded as on the item. `nil` if the
  ///   scale is too short.
  public func limits(
    in measured: [MeasurementKind: MeasurementValues], settings: ItemSettings, locale: Locale
  ) -> ItemSettings.Limits? {
    let scale = subject(
      for: values(in: measured), in: measured, settings: settings, locale: locale
    ).scale
    return ItemSettings.Limits(
      scale.lowest, scale.highest, in: unit(for: settings, in: locale))
  }
}
