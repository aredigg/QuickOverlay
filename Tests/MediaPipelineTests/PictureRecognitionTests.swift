// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreMedia
import Telemetry
import TestSupport
import Testing

@testable import MediaPipeline

/// `PictureRecognitionTests` guards that an old picture is never taken for the right one.
///
/// macOS hands over an old picture so rarely that a test with a real player would nearly always
/// miss it. So these tests play the part of macOS.
@Suite struct PictureRecognitionTests {
  /// `pictures` is what the recording has.
  ///
  /// `Range<Int>`. 60 pictures in a second, for one second.
  private static let pictures = 0..<60

  /// `recording()` describes the recording.
  ///
  /// - Returns: `NumberedPictures`. With all its pictures.
  /// - Throws: `any Error`. If the app refuses the video.
  private func recording() async throws -> NumberedPictures {
    var video = TestVideo()
    let track = TestTrack.pictures(width: 1920, height: 1080)
    video.add(Self.pictures.map { _ in [1] }, lasting: track.timescale / 60, as: track)
    let joined = JoinedVideo([try await RecordedVideo(MemoryFile(video.bytes))])
    return NumberedPictures(try #require(await joined.pictureTimes()), in: 1)
  }

  /// `start(of:)` is when a picture appears, and the one before it disappears.
  ///
  /// - Parameter picture: `Int`. The picture.
  /// - Returns: `CMTime`. In the recording.
  private func start(of picture: Int) -> CMTime {
    CMTime(value: Int64(picture), timescale: 60)
  }

  /// `target(in:)` is where the player jumps to.
  ///
  /// - Parameter picture: `Int`. The picture.
  /// - Returns: `CMTime`. A little after the picture has appeared.
  private func target(in picture: Int) -> CMTime {
    start(of: picture) + CMTime(value: 2, timescale: 1000)
  }

  /// `everyPictureIsRecognized()` fails if the right picture is refused, or gets a wrong number.
  ///
  /// After a jump, macOS asks for a moment within the picture. While the film is played, it asks
  /// for the start of each picture, or for the end if the film is played backwards. If the picture
  /// is followed by a pause, it asks for a moment that is a little earlier than its end.
  @Test func everyPictureIsRecognized() async throws {
    let recording = try await recording()
    for picture in Self.pictures {
      var recognition = PictureRecognition()
      for time in [target(in: picture), start(of: picture)] {
        let number = recognition.number(at: time, for: start(of: picture), in: recording)
        #expect(number == picture)
      }
      recognition.direction = .minus
      for time in [target(in: picture), start(of: picture + 1)] {
        #expect(recognition.number(at: time, for: time, in: recording) == picture)
      }
      let end = target(in: picture) + CMTime(value: 1, timescale: 1000)
      #expect(recognition.number(at: target(in: picture), for: end, in: recording) == picture)
    }
  }

  /// `anOldPictureIsNeverTakenForAnother()` fails if macOS hands over an old picture after a jump,
  /// and it gets the number of the one that was asked for.
  ///
  /// While the film is played backwards, the old one can know when it starts, or when it ends.
  @Test func anOldPictureIsNeverTakenForAnother() async throws {
    let recording = try await recording()
    var recognition = PictureRecognition()
    for old in Self.pictures {
      for wanted in Self.pictures where wanted != old {
        let time = target(in: wanted)
        recognition.direction = nil
        #expect(recognition.number(at: time, for: start(of: old), in: recording) == nil)
        recognition.direction = .minus
        for own in [start(of: old), start(of: old + 1)] {
          #expect(recognition.number(at: time, for: own, in: recording) == nil)
        }
      }
    }
  }

  /// `nothingCountsUntilEverythingOldHasCome(direction:)` fails if a picture from before a stop is
  /// seen after it.
  ///
  /// macOS can ask for it at any moment before the first picture of the recording comes. It can
  /// even look exactly like the right one: if the film was played backwards, the old picture only
  /// knows when it ends, and this is when the next one starts. It does not help either if the
  /// second picture seems to have come, or if an old one comes in the place of the first.
  ///
  /// - Parameter direction: `FloatingPointSign`. How the film was played before the stop.
  /// - Throws: `any Error`. If the app refuses the video.
  @Test(arguments: [FloatingPointSign.plus, .minus]) func nothingCountsUntilEverythingOldHasCome(
    direction: FloatingPointSign
  ) async throws {
    let recording = try await recording()
    var recognition = PictureRecognition()
    for picture in Self.pictures {
      let (own, time) = (start(of: picture), target(in: picture))
      recognition.hold()
      recognition.direction = direction
      for old in 0...picture {
        let moment = start(of: old + 1)
        #expect(recognition.number(at: moment, for: moment, in: recording) == nil)
      }
      recognition.direction = nil
      recognition.release()
      let (second, first) = (recording.detours[0], recording.detours[1])
      let early = [
        (time, own), (second, start(of: 1)), (first, start(of: 30)), (time, own),
        (first, start(of: 0)),
      ]
      for (moment, seen) in early {
        #expect(recognition.number(at: moment, for: seen, in: recording) == nil)
      }
      #expect(recognition.number(at: time, for: own, in: recording) == picture)
    }
  }

  /// `detoursAreNeverHandedOver()` fails if a picture flashes up that the player only passes on its
  /// way to another one.
  ///
  /// This is only about the two moments to which the player goes for this reason. Somebody can want
  /// to see the same two pictures.
  @Test func detoursAreNeverHandedOver() async throws {
    let recording = try await recording()
    var recognition = PictureRecognition()
    for (picture, detour) in zip([1, 0], recording.detours) {
      #expect(recognition.number(at: detour, for: start(of: picture), in: recording) == nil)
      let time = target(in: picture)
      #expect(recognition.number(at: time, for: start(of: picture), in: recording) == picture)
    }
  }

  /// `aDamagedFirstPictureDoesNotStopEverything()` fails if a film cannot be used after a stop,
  /// because its first picture is damaged and never comes.
  ///
  /// The player repeats a jump up to five times.
  @Test func aDamagedFirstPictureDoesNotStopEverything() async throws {
    let recording = try await recording()
    var recognition = PictureRecognition()
    recognition.hold()
    recognition.release()
    let numbers = (0...5).map { _ in
      _ = recognition.number(at: recording.detours[1], for: nil, in: recording)
      return recognition.number(at: target(in: 7), for: start(of: 7), in: recording)
    }
    #expect(numbers.last == 7)
    #expect(recognition.number(at: target(in: 8), for: nil, in: recording) == nil)
  }
}
