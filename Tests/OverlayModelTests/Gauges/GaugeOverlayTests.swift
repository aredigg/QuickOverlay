// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Telemetry
import TestSupport
import Testing

@testable import OverlayModel

/// `GaugeOverlayTests` guards that a gauge on a video shows what was measured at each moment.
@Suite(.usesFonts) struct GaugeOverlayTests {
  /// `series(_:)` invents readings.
  ///
  /// - Parameter values: `[Double]`. One for each second, in standard units.
  /// - Returns: `SampleSeries<Double>`. The first one is at zero.
  /// - Throws: `any Error`. If the readings are refused.
  private func series(_ values: [Double]) throws -> SampleSeries<Double> {
    let times = values.indices.map { SourceTime(nanoseconds: Int64($0) * 1_000_000_000) }
    let moments = try #require(SampleTimes(times))
    return try #require(SampleSeries(times: moments, values: values))
  }

  /// `theDialFollowsTheVideo()` fails if the needle belongs to another moment than the picture, if
  /// the number belongs to another one than the start of the present half of a second, if the
  /// needle stands still between two readings, or if an old value stays after the last reading.
  ///
  /// The user wants to see 0 where nothing was measured, and not a gauge without a needle.
  @Test func theDialFollowsTheVideo() throws {
    let typesetter = Typesetter()
    let subject = GaugeSubject(
      "Speed", unit: .kilometersPerHour, scale: GaugeScale(upTo: 40),
      locale: Locale(identifier: "en_US"))
    let overlay = GaugeOverlay(
      of: subject, values: try series([5, 10, 20, .nan]), changesPerSecond: 2,
      style: DialGauge.self,
      size: [300, 200],
      at: [400, 700])
    let dial = DialGauge(of: subject, size: [300, 200], typesetter: typesetter)
    let expected =
      [
        (0, 5, 5), (0.499, 7.495, 5), (0.5, 7.5, 7.5), (0.75, 8.75, 7.5), (1, 10, 10),
        (1.75, 17.5, 15), (2, 20, 20), (2.25, 0, 20), (2.5, 0, 0), (3, 0, 0), (3.5, 0, 0),
      ] as [(Double, Double, Double)]
    for (moment, needle, number) in expected {
      let content = dial.list(for: subject.reading(of: needle, saying: number), with: typesetter)
      let group = DisplayGroup(content, transform: DisplayTransform(offset: [400, 700]))
      let time = VideoTime(nanoseconds: Int64(moment * 1e9))
      #expect(overlay.list(at: time, with: typesetter) == DisplayList([.group(group)]), "\(moment)")
    }
  }

  /// `text(in:)` collects everything that is written.
  ///
  /// - Parameter list: `DisplayList`. What is drawn.
  /// - Returns: `[String]`. All texts, from back to front.
  private func text(in list: DisplayList) -> [String] {
    list.elements.flatMap { element -> [String] in
      switch element {
      case .group(let group): text(in: group.content)
      case .text(let line, _, _): [line.text]
      default: []
      }
    }
  }

  /// `theSpeedHasTheUnitOfTheRegion(_:number:unit:end:)` fails if the speed is shown in a unit that
  /// nobody uses where the user lives, or if the number or the scale was not converted.
  ///
  /// - Parameters:
  ///   - region: `String`. Apple's name for the language and region.
  ///   - number: `String`. What 10 meters per second are there.
  ///   - unit: `String`. The name of the unit.
  ///   - end: `String`. The number at the upper end of the scale.
  /// - Throws: `any Error`. If the readings are refused.
  @Test(
    arguments: [
      ("nb_NO", "36", "km/t", "40"), ("en_DE", "36", "km/h", "40"), ("en_US", "22", "mph", "25"),
      ("en_GB", "22", "mph", "25"),
    ])
  func theSpeedHasTheUnitOfTheRegion(
    _ region: String, number: String, unit: String, end: String
  ) throws {
    let (typesetter, speed) = (Typesetter(), try series([10, 10]))
    let dial = ItemOverlay(
      [.speedDial], in: [.groundSpeed: .numbers(speed)],
      layout: ItemLayout([.speedDial], in: [1920, 1080]),
      locale: Locale(identifier: region))
    let texts = text(in: dial.list(at: VideoTime(nanoseconds: 0), with: typesetter))
    #expect(texts.contains(number) && texts.contains(unit))
    #expect(texts.compactMap(Int.init).max() == Int(end))
  }

  /// `theSpeedAlongTheGroundComesFirst()` fails if a dial shows something else than a speedometer
  /// would, although the camera has measured it, or if there is none for a video without speed.
  @Test func theSpeedAlongTheGroundComesFirst() throws {
    let typesetter = Typesetter()
    let (ground, space) = (try series([10, 10]), try series([20, 20]))
    func number(_ measured: [MeasurementKind: MeasurementValues]) -> String? {
      let dial = ItemOverlay(
        [.speedDial], in: measured, layout: ItemLayout([.speedDial], in: [1920, 1080]),
        locale: Locale(identifier: "nb_NO")
      )
      .list(at: VideoTime(nanoseconds: 0), with: typesetter)
      return text(in: dial).last
    }
    #expect(number([.groundSpeed: .numbers(ground), .spaceSpeed: .numbers(space)]) == "36")
    #expect(number([.spaceSpeed: .numbers(space)]) == "72")
    #expect(number([.height: .numbers(space)]) == "0" && number([:]) == "0")
  }

  /// `theNumberCanBeRead()` fails if the number of the speed changes so often that nobody can read
  /// it, if it changes too rarely, or if the needle does not move with every picture.
  ///
  /// - Throws: `any Error`. If the readings are refused.
  @Test func theNumberCanBeRead() throws {
    let (typesetter, speed) = (Typesetter(), try series([0, 20, 40]))
    let dial = ItemOverlay(
      [.speedDial], in: [.groundSpeed: .numbers(speed)],
      layout: ItemLayout([.speedDial], in: [1920, 1080]),
      locale: Locale(identifier: "nb_NO"))
    let lists = (0..<120).map { frame in
      dial.list(at: VideoTime(nanoseconds: frame * 1_000_000_000 / 60), with: typesetter)
    }
    let numbers = lists.compactMap { text(in: $0).last }
    #expect(Set(numbers) == ["0", "18", "36", "54", "72", "90", "108", "126"])
    #expect(
      zip(lists, lists.dropFirst()).allSatisfy(!=) && numbers[14] == "0" && numbers[15] == "18")
  }

  /// `everyPaceIsPossible(changes:numbers:)` fails if a number stops the app, or stays for another
  /// time than it should, because a second cannot be divided evenly or because nobody has chosen a
  /// sensible pace.
  ///
  /// - Parameters:
  ///   - changes: `Int`. How often the number may change in a second.
  ///   - numbers: `Int`. How many numbers are seen in two seconds.
  /// - Throws: `any Error`. If the readings are refused.
  @Test(arguments: [(0, 2), (1, 2), (3, 6), (7, 14), (10, 20)])
  func everyPaceIsPossible(changes: Int, numbers: Int) throws {
    let subject = GaugeSubject(
      "", unit: .kilometersPerHour, scale: GaugeScale(upTo: 1000),
      locale: Locale(identifier: "en_US"))
    let gauge = GaugeOverlay(
      of: subject, values: try series([0, 100, 200]), changesPerSecond: changes,
      style: DigitGauge.self, size: [300, 200], at: [0, 0])
    let typesetter = Typesetter()
    let texts = (0..<400).compactMap { number in
      text(in: gauge.list(at: VideoTime(nanoseconds: number * 5_000_000), with: typesetter)).last
    }
    #expect(Set(texts).count == numbers)
  }

  /// `nothingIsNotCold()` fails if a gauge without values shows the absolute zero of temperature,
  /// or the loudest sound that there is.
  @Test func nothingIsNotCold() throws {
    let scale = try #require(GaugeScale(from: -40, to: 50, step: 10))
    let typesetter = Typesetter()
    let units = [MeasurementUnit.celsius, .fahrenheit, .decibels, .kilometersPerHour]
    let numbers = units.map { unit in
      let subject = GaugeSubject(
        "", unit: unit, scale: scale, locale: Locale(identifier: "en_US"))
      let gauge = GaugeOverlay(
        of: subject, values: nil, changesPerSecond: 4, style: DigitGauge.self, size: [300, 200],
        at: [0, 0])
      return text(in: gauge.list(at: VideoTime(nanoseconds: 0), with: typesetter)).last
    }
    #expect(numbers == ["0", "0", "-40", "0"])
  }

  /// `aDialWithoutSpeedIsReadable()` fails if the scale of a dial that only shows 0 reaches to a
  /// speed that nothing explains.
  @Test func aDialWithoutSpeedIsReadable() {
    let dial = ItemOverlay(
      [.speedDial], in: [:], layout: ItemLayout([.speedDial], in: [1920, 1080]),
      locale: Locale(identifier: "nb_NO"))
    let texts = text(in: dial.list(at: VideoTime(nanoseconds: 0), with: Typesetter()))
    #expect(texts.compactMap(Int.init).max() == 10 && texts.contains("km/t"))
  }

  /// `aMistakeDoesNotSpoilTheScale()` fails if the needle can hardly be seen to move, because the
  /// receiver has once claimed a speed that nobody has.
  ///
  /// The number still shows what was measured.
  ///
  /// - Throws: `any Error`. If the readings are refused.
  @Test func aMistakeDoesNotSpoilTheScale() throws {
    let (speed, dilution) = (try series([10, 500, 10]), try series([1, 20, 1]))
    let dial = ItemOverlay(
      [.speedDial], in: [.groundSpeed: .numbers(speed), .dilution: .numbers(dilution)],
      layout: ItemLayout([.speedDial], in: [1920, 1080]), locale: Locale(identifier: "nb_NO"))
    let list = dial.list(at: VideoTime(nanoseconds: 1_000_000_000), with: Typesetter())
    let numbers = text(in: list).compactMap { Int($0.filter(\.isNumber)) }
    #expect(numbers.contains(1800) && numbers.filter { $0 != 1800 }.max() == 40)
  }

  /// `theDialStaysInsideThePicture(width:height:)` fails if the dial touches the edge of a picture,
  /// or if it is somewhere else than at the bottom left.
  ///
  /// - Parameters:
  ///   - width: `Double`. How wide the picture is, in units of the overlay.
  ///   - height: `Double`. How high it is.
  /// - Throws: `any Error`. If the readings are refused.
  @Test(arguments: [(1920, 1080), (1080, 1920), (1080, 1080), (3840, 1080)] as [(Double, Double)])
  func theDialStaysInsideThePicture(width: Double, height: Double) throws {
    let speed = try series([10, 10])
    let dial = ItemOverlay(
      [.speedDial], in: [.groundSpeed: .numbers(speed)],
      layout: ItemLayout([.speedDial], in: [width, height]),
      locale: Locale(identifier: "nb_NO"))
    let list = dial.list(at: VideoTime(nanoseconds: 0), with: Typesetter())
    guard case .group(let group)? = list.elements.first,
      case .group(let back)? = group.content.elements.first,
      case .shape(.circle(let center, let radius), _)? = back.content.elements.first
    else {
      Issue.record("There is no dial.")
      return
    }
    let middle = group.transform.place(of: center)
    #expect(radius > 120 && radius < 200)
    #expect(abs(middle.x - radius - 54) < 1e-9 && abs(height - middle.y - radius - 54) < 1e-9)
  }
}
