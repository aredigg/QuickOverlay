// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import OverlayFoundation
import Telemetry

/// `VideoFacts` is what the user can read about a recording.
///
/// ## Purpose
///
/// Turns the details of the files into words, apart from the view, so that it can be tested.
/// Everything that a file does not tell is left out.
struct VideoFacts {
  /// `Fact` is one line.
  ///
  /// ## Purpose
  ///
  /// Holds together a name, what belongs to it, and what should be known about that.
  struct Fact: Hashable {
    /// `name` tells what it is about.
    ///
    /// `String`. Such as "Camera".
    let name: String

    /// `value` is the fact.
    ///
    /// `String`. Such as "HERO9 Black".
    let value: String

    /// `note` stands below in small letters.
    ///
    /// `String?`. `nil` for most facts.
    var note: String?
  }

  /// `video` is the recording.
  ///
  /// `JoinedVideo`. With all of its files.
  private let video: JoinedVideo

  /// `locale` decides how numbers and dates are written.
  ///
  /// `Locale`. That of the user, except in tests.
  private let locale: Locale

  /// `init(of:locale:)` prepares the facts about a recording.
  ///
  /// - Parameters:
  ///   - video: `JoinedVideo`. The recording.
  ///   - locale: `Locale`. Decides how numbers and dates are written.
  init(of video: JoinedVideo, locale: Locale = .current) {
    self.video = video
    self.locale = locale
  }

  /// `general` is what every video can tell.
  ///
  /// `[Fact]`. From the camera to the number of marks.
  var general: [Fact] {
    let first = video.parts.first?.video
    let marks = video.parts.reduce(0) { $0 + $1.video.telemetry.highlights.count }
    let date = first?.movie.details.date
    let doubt = date?.offset == nil ? String(localized: .unknownTimeZone) : nil
    return [
      fact(.camera, video.camera), fact(.date, date.map(text), note: doubt),
      fact(.length, video.lengthText),
      fact(.fileCount, video.parts.count > 1 ? text(video.parts.count) : nil),
      fact(.pictureSize, video.sizeText),
      fact(.frameRate, first?.pictures?.picture?.rate.map(text)),
      fact(.videoFormat, first?.pictures?.formatName),
      fact(.highlights, marks > 0 ? text(marks) : nil),
    ].compactMap(\.self)
  }

  /// `settings` is how the camera was set.
  ///
  /// `[Fact]`. Always in the same order. Empty if the camera does not write its settings.
  var settings: [Fact] {
    let found = video.parts.first?.video.telemetry.settings ?? [:]
    return SettingKind.allCases.compactMap { kind in
      fact(kind.name, found[kind].flatMap { text(for: $0, of: kind) })
    }
  }

  /// `facts(about:)` tells what the sensors have measured, and how often.
  ///
  /// - Parameter sensors: `[FoundSensor]`. All sensors of the recording.
  /// - Returns: `[Fact]`. One for each, and the receiver for satellites first. Sensors that the app
  ///   does not know are last, and have the names that the camera gave them.
  func facts(about sensors: [FoundSensor]) -> [Fact] {
    let order = MeasurementKind.allCases
    let sorted = sensors.sorted { first, second in
      let places = [first, second].map { sensor in
        sensor.kinds.first.flatMap(order.firstIndex) ?? order.count
      }
      return places[0] < places[1]
    }
    return sorted.map { sensor in
      let kinds = sensor.kinds.map { String(localized: $0.name) }
      let isReceiver = sensor.kinds.contains(.place)
      let name = isReceiver ? String(localized: .satellites) : kinds.first ?? sensor.name
      let digits = sensor.rate < 9.95 ? 1 : 0
      let rate = sensor.rate.formatted(
        .number.precision(.fractionLength(0...digits)).locale(locale))
      return Fact(
        name: name, value: String(localized: .timesPerSecond(rate: rate)),
        note: kinds.count > 1 ? kinds.joined(separator: " · ") : nil)
    }
  }

  /// `fact(_:_:note:)` puts a line together.
  ///
  /// - Parameters:
  ///   - name: `LocalizedStringResource`. What it is about.
  ///   - value: `String?`. The fact, if the file tells it.
  ///   - note: `String?`. What should be known about it.
  /// - Returns: `Fact?`. `nil` without a value.
  private func fact(
    _ name: LocalizedStringResource, _ value: String?, note: String? = nil
  ) -> Fact? {
    value.map { Fact(name: String(localized: name), value: $0, note: note) }
  }

  /// `text(_:)` writes a whole number.
  ///
  /// - Parameter count: `Int`. A number of things.
  /// - Returns: `String`. As the user writes numbers.
  private func text(_ count: Int) -> String { count.formatted(.number.locale(locale)) }

  /// `text(_:)` writes when a recording was made.
  ///
  /// - Parameter date: `StatedTime`. What the file tells.
  /// - Returns: `String`. The time on the clock of the camera, not on that of this Mac.
  private func text(_ date: StatedTime) -> String {
    let zone = TimeZone(secondsFromGMT: Int(date.offset?.components.seconds ?? 0)) ?? .gmt
    return date.time.date.formatted(
      Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, timeZone: zone))
  }

  /// `text(_:)` writes how many pictures are shown in a second.
  ///
  /// - Parameter rate: `FrameRate`. The exact rate.
  /// - Returns: `String`. With two decimals if it is not a whole number, such as 59.94.
  private func text(_ rate: FrameRate) -> String {
    let number = rate.perSecond.formatted(
      .number.precision(.fractionLength(0...2)).locale(locale))
    return String(localized: .framesPerSecond(rate: number))
  }

  /// `text(for:of:)` writes how something was set.
  ///
  /// - Parameters:
  ///   - value: `SettingValue`. The setting.
  ///   - kind: `SettingKind`. What was set.
  /// - Returns: `String?`. Words of the camera stay as they are, because its menus use them too.
  private func text(for value: SettingValue, of kind: SettingKind) -> String? {
    switch value {
    case .text(let words): return words
    case .state(let isOn): return String(localized: isOn ? .on : .off)
    case .number(let number):
      guard let unit = kind.quantity?.preferredUnit(for: locale) else {
        return TimeZone(secondsFromGMT: Int(number))?
          .localizedName(for: .shortStandard, locale: locale)
      }
      guard unit != .unitless else {
        return number.formatted(.number.grouping(.never).locale(locale))
      }
      let formatter = ValueFormatter(
        unit: unit, decimals: kind == .exposureCorrection ? 1 : 0, locale: locale)
      return formatter.text(for: number).map {
        unit.symbolTouchesNumber ? $0 + formatter.symbol : "\($0) \(formatter.symbol)"
      }
    }
  }
}
