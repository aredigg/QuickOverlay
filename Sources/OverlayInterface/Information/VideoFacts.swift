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
  /// `video` is the recording.
  ///
  /// `JoinedVideo`. With all of its files.
  private let video: JoinedVideo

  /// `writer` turns numbers and dates into words.
  ///
  /// `FactWriter`. In the way of the user.
  private let writer: FactWriter

  /// `init(of:locale:)` prepares the facts about a recording.
  ///
  /// - Parameters:
  ///   - video: `JoinedVideo`. The recording.
  ///   - locale: `Locale`. Decides how numbers and dates are written.
  init(of video: JoinedVideo, locale: Locale = .current) {
    self.video = video
    writer = FactWriter(locale: locale)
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
      writer.fact(.camera, video.camera),
      writer.fact(.date, date.map { writer.text($0) }, note: doubt),
      writer.fact(.length, video.lengthText),
      writer.fact(.fileCount, video.parts.count > 1 ? writer.number(video.parts.count) : nil),
      writer.fact(.pictureSize, video.sizeText),
      writer.fact(.frameRate, first?.pictures?.picture?.rate.map(text)),
      writer.fact(.videoFormat, first?.pictures?.formatName),
      writer.fact(.highlights, marks > 0 ? writer.number(marks) : nil),
    ].compactMap(\.self)
  }

  /// `settings` is how the camera was set.
  ///
  /// `[Fact]`. Always in the same order. Empty if the camera does not write its settings.
  var settings: [Fact] {
    let found = video.parts.first?.video.telemetry.settings ?? [:]
    return SettingKind.allCases.compactMap { kind in
      writer.fact(kind.name, found[kind].flatMap { text(for: $0, of: kind) })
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
      let rate = writer.number(sensor.rate, decimals: sensor.rate < 9.95 ? 1 : 0)
      return Fact(
        name: name, value: String(localized: .timesPerSecond(rate: rate)),
        note: kinds.count > 1 ? kinds.joined(separator: " · ") : nil)
    }
  }

  /// `text(_:)` writes how many pictures are shown in a second.
  ///
  /// - Parameter rate: `FrameRate`. The exact rate.
  /// - Returns: `String`. With two decimals if it is not a whole number, such as 59.94.
  private func text(_ rate: FrameRate) -> String {
    String(localized: .framesPerSecond(rate: writer.number(rate.perSecond, decimals: 2)))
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
      return switch kind.quantity {
      case nil: writer.zone(Int(number))
      case .number: writer.code(number)
      case let quantity?:
        writer.text(number, quantity, decimals: kind == .exposureCorrection ? 1 : 0)
      }
    }
  }
}
