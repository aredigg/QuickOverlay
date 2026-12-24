// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation

/// `GoProHeader` is what a camera wrote about a recording beside the streams.
///
/// ## Purpose
///
/// Finds the settings and the marked moments. Serial numbers and other numbers that identify a
/// camera or a recording are never read, so nobody publishes them by mistake.
struct GoProHeader: Sendable {
  /// `camera` is the name of the model.
  ///
  /// `String?`. Such as "HERO9 Black". `nil` if it is missing, as in the oldest models.
  let camera: String?

  /// `settings` tells how the camera was set.
  ///
  /// `[SettingKind: SettingValue]`. Only those that the camera wrote.
  let settings: [SettingKind: SettingValue]

  /// `highlights` are the marked moments.
  ///
  /// `[Highlight]`. In the order of time.
  let highlights: [Highlight]

  /// `problems` tells what is damaged.
  ///
  /// `[FileError]`. Empty if everything could be read.
  let problems: [FileError]

  /// `Form` tells how a setting is written.
  ///
  /// ## Purpose
  ///
  /// Lets a table describe all settings.
  private enum Form {
    /// `text` is a word.
    case text

    /// `state` is the letter Y or N.
    case state

    /// `number(factor:)` is a number, also if it is written as a text.
    ///
    /// - Parameter factor: `Double`. What one step is worth in standard units.
    case number(factor: Double)
  }

  /// `forms` tells what each entry means.
  ///
  /// `[FourCharacterCode: (kind: SettingKind, form: Form)]`. All others are not used.
  private static let forms: [FourCharacterCode: (kind: SettingKind, form: Form)] = [
    "FMWR": (.firmware, .text), "VFOV": (.fieldOfView, .text),
    "ZFOV": (.viewAngle, .number(factor: .pi / 180)), "DZOM": (.digitalZoom, .state),
    "EISE": (.stabilization, .state), "EISA": (.stabilizationMode, .text),
    "PRTN": (.manualControl, .state), "PTWB": (.whiteBalance, .text),
    "PTCL": (.colorProfile, .text), "PTSH": (.sharpness, .text), "EXPT": (.exposureMode, .text),
    "PTEV": (.exposureCorrection, .number(factor: 1)),
    "PIMN": (.lowestSensitivity, .number(factor: 1)),
    "PIMX": (.highestSensitivity, .number(factor: 1)), "AUDO": (.sound, .text),
    "TZON": (.timeZone, .number(factor: 60)),
  ]

  /// `views` are the names of the shapes of the picture.
  ///
  /// `[String: String]`. The camera writes only a letter.
  private static let views = ["L": "Linear", "W": "Wide", "S": "SuperView", "H": "HyperView"]

  /// `init(_:)` reads the header.
  ///
  /// A view angle of zero is left out. The MAX writes it if it records in all directions.
  ///
  /// - Parameter boxes: `[Box]`. What the maker wrote beside the tracks of the video.
  init(_ boxes: [Box]) {
    var problems: [FileError] = []
    var camera: String?
    var settings: [SettingKind: SettingValue] = [:]
    var highlights: [Highlight] = []
    let content = boxes.first { $0.type == "GPMF" }?.content
    for device in content?.entries(noting: &problems) ?? [] where device.key == "DEVC" {
      let entries = device.content.entries(noting: &problems)
      let streams = entries.filter { $0.key == "STRM" }.map(\.content)
      switch entries.first(where: { $0.key == "DVID" })?.text {
      case "HLMT":
        for stream in streams.isEmpty ? [device.content] : streams {
          highlights += Self.highlights(in: stream, noting: &problems)
        }
      default:
        guard entries.contains(where: { $0.key == "DVNM" && $0.text.hasSuffix("Global Settings") })
        else { continue }
        for entry in entries + streams.flatMap({ $0.entries(noting: &problems) }) {
          if entry.key == "MINF", !entry.text.isEmpty { camera = entry.text }
          guard let (kind, form) = Self.forms[entry.key] else { continue }
          settings[kind] = Self.value(of: entry, as: form)
        }
      }
    }
    if case .text(let letter)? = settings[.fieldOfView], let name = Self.views[letter] {
      settings[.fieldOfView] = .text(name)
    }
    if settings[.viewAngle] == .number(0) { settings[.viewAngle] = nil }
    if highlights.isEmpty, let list = boxes.first(where: { $0.type == "HMMT" })?.content {
      highlights = Self.highlights(inOld: list)
    }
    self.camera = camera
    self.settings = settings
    self.highlights = highlights.sorted { $0.time < $1.time }
    self.problems = problems
  }

  /// `value(of:as:)` reads a setting.
  ///
  /// - Parameters:
  ///   - entry: `GPMFEntry`. The entry with the setting.
  ///   - form: `Form`. How it is written.
  /// - Returns: `SettingValue?`. `nil` if it is empty, damaged, or stated as unknown.
  private static func value(of entry: GPMFEntry, as form: Form) -> SettingValue? {
    switch form {
    case .text: ["", "N/A", "Y", "N"].contains(entry.text) ? nil : .text(entry.text)
    case .state: ["Y": .state(true), "N": .state(false)][entry.text]
    case .number(let factor):
      (Double(entry.text) ?? (try? entry.numbers())?.first)
        .flatMap { $0.isFinite ? .number($0 * factor) : nil }
    }
  }

  /// `highlights(in:noting:)` reads the marks of a HERO6 or a newer camera.
  ///
  /// - Parameters:
  ///   - content: `ByteView`. The marks, with the entries that explain them.
  ///   - problems: `inout [FileError]`. Damage is added to it.
  /// - Returns: `[Highlight]`. In the order of the file. Empty if there are none.
  private static func highlights(
    in content: ByteView, noting problems: inout [FileError]
  ) -> [Highlight] {
    guard let stream = GPMFStream(content, noting: &problems), stream.key == "HLMT" else {
      return []
    }
    do throws(FileError) {
      let columns = try stream.columns().map(\.values)
      let kinds = try stream.codes(at: 24)
      guard columns.count >= 3 else { throw stream.damage() }
      return kinds.indices.map { row in
        let start = min(columns[0][row], columns[1][row])
        let end = max(columns[0][row], columns[2][row])
        return Highlight(
          time: time(milliseconds: columns[0][row]), start: time(milliseconds: start),
          end: time(milliseconds: end), isAutomatic: kinds[row] != "MANL")
      }
    } catch {
      problems.append(error)
      return []
    }
  }

  /// `highlights(inOld:)` reads the marks of a HERO5 or an older camera.
  ///
  /// - Parameter list: `ByteView`. The number of marks, and then the time of each one.
  /// - Returns: `[Highlight]`. All were made by hand. Empty if there are none.
  private static func highlights(inOld list: ByteView) -> [Highlight] {
    guard let count = try? list.number(at: 0, as: UInt32.self),
      let times = try? list.numbers(at: 4, count: Int(count), as: UInt32.self)
    else { return [] }
    return times.map { milliseconds in
      let time = time(milliseconds: Double(milliseconds))
      return Highlight(time: time, start: time, end: time, isAutomatic: false)
    }
  }

  /// `time(milliseconds:)` turns the time of a mark into a moment.
  ///
  /// - Parameter milliseconds: `Double`. From the start of the video. At most 2³².
  /// - Returns: `SourceTime`. The moment.
  private static func time(milliseconds: Double) -> SourceTime {
    SourceTime(nanoseconds: Int64(milliseconds * 1e6))
  }
}
