// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import MovieContainer
import OverlayFoundation
import Telemetry
import TestSupport
import Testing

@testable import MediaPipeline

/// `PlayableRecordingTests` guards that a recording in several files is played like one file, and
/// that the user learns why it cannot be played.
@Suite(.serialized, .timeLimit(Projector.patience)) @MainActor struct PlayableRecordingTests {
  /// `pitches(in:)` finds out what is heard.
  ///
  /// - Parameter recording: `PlayableRecording`. The recording.
  /// - Returns: `[Int]`. The pitch for each tenth of a second, in hertz. 0 if it is silent.
  /// - Throws: `any Error`. If macOS cannot read the sound.
  private func pitches(in recording: PlayableRecording) async throws -> [Int] {
    let reader = try AVAssetReader(asset: recording.sequence)
    let output = AVAssetReaderAudioMixOutput(
      audioTracks: recording.sequence.tracks(withMediaType: .audio),
      audioSettings: [
        AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
        AVLinearPCMIsNonInterleaved: false,
      ])
    let provider = reader.outputProvider(for: output)
    try reader.start()
    var isHigh: [Bool] = []
    while let sample = try await provider.next() {
      guard case .dataBuffer(let block) = sample.content else { continue }
      let bytes = block.regions.flatMap(\.self)
      isHigh += stride(from: 1, to: bytes.count, by: 2).map { Int8(bitPattern: bytes[$0]) >= 8 }
    }
    return stride(from: 0, to: isHigh.count - 4799, by: 4800).map { start in
      let part = isHigh[start..<start + 4800]
      return 10 * zip(part, part.dropFirst()).count { !$0 && $1 }
    }
  }

  /// `soundFitsThePictures()` fails if a file is heard while another one is seen.
  ///
  /// The sound of a real file is often a little longer than its pictures, or shorter. Here, this is
  /// exaggerated. The second file has a sound that is switched off, the third one has another kind
  /// of sound, and the last one has two sounds. A short one is followed by a pause, a long one is
  /// cut. macOS moves a sound by some thousandths of a second if it has to convert it, so the pitch
  /// where a sound starts or ends is not quite right.
  @Test func soundFitsThePictures() async throws {
    let starts = (0..<10).map { Int64($0) * 9000 }
    var tones = [
      [TestTone(pitch: 500, length: 1.3)], [TestTone(pitch: 1000, length: 1)],
      [TestTone(pitch: 900, length: 0.6)],
      [TestTone(pitch: 700, length: 1.1), TestTone(pitch: 700, length: 0.4)],
    ]
    tones[1][0].isEnabled = false
    tones[2][0].rate = 44_100
    tones[2][0].channelCount = 1
    let folder = try TemporaryFolder()
    var places: [URL] = []
    for (number, tones) in tones.enumerated() {
      var film = NumberedFilm("\(number)", starts: starts, shown: 0..<Int64.max)
      film.film.tones = tones
      let place = folder.place.appending(path: "\(number).mov")
      try await film.write(to: place)
      places.append(place)
    }
    let video = try await FilmViewer.video(of: places)
    let recording = try #require(try await PlayableRecording(video, from: places))
    let expected = [(500, 10), (0, 10), (900, 6), (0, 4), (700, 10)].flatMap { pitch, count in
      Array(repeating: pitch, count: count)
    }
    let found = try await pitches(in: recording)
    #expect(found.count == expected.count)
    #expect(zip(found, expected).allSatisfy { abs($0 - $1) <= 40 }, "\(found)")
    #expect(recording.sequence.tracks(withMediaType: .audio).count == 3)
  }

  /// `aPauseAtTheStartIsFilled()` fails if a film that begins with a pause has no picture there.
  ///
  /// The player goes to the start of the film after every stop. If nothing came there, it would
  /// have to try again and again.
  @Test func aPauseAtTheStartIsFilled() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[3]])
    let video = try await FilmViewer.video(of: films.places)
    let recording = try #require(try await PlayableRecording(video, from: films.places))
    let pictures = try #require(recording.sequence.tracks(withMediaType: .video).first)
    let first = try #require(pictures.segments.first)
    let second = CMTime(recording.times.starts[1])
    #expect(recording.times.starts[0].nanoseconds > 0)
    #expect(!first.isEmpty && first.timeMapping.target.start == .zero)
    #expect(CMTimeAbsoluteValue(first.timeMapping.target.end - second) <= .microsecond)
  }

  /// `recordingsThatCannotBePlayedAreExplained()` fails if the user sees nothing, and does not
  /// learn why.
  ///
  /// Some cameras store their pictures with CineForm. The app can read such a file, but macOS has
  /// no decoder for it.
  @Test func recordingsThatCannotBePlayedAreExplained() async throws {
    var track = TestTrack.pictures(width: 1920, height: 1080)
    track.format = "CFHD"
    var video = TestVideo()
    video.add([[1], [2]], lasting: 15_000, as: track)
    var sound = TestVideo()
    sound.add([[1]], lasting: 1000, as: TestTrack())
    let folder = try TemporaryFolder()
    let places = ["foreign.mov", "silent.mov"].map { [place = folder.place] in
      place.appending(path: $0)
    }
    try Data(video.bytes).write(to: places[0])
    try Data(sound.bytes).write(to: places[1])
    let foreign = try await FilmViewer.video(of: [places[0]])
    await #expect(throws: PlaybackError.noDecoder) {
      _ = try await PlayableRecording(foreign, from: [places[0]])
    }
    let missing = folder.place.appending(path: "missing.mov")
    await #expect(throws: PlaybackError.refused(code: AVError.unknown.rawValue)) {
      _ = try await PlayableRecording(foreign, from: [missing])
    }
    let silent = try await FilmViewer.video(of: [places[1]])
    #expect(try await PlayableRecording(silent, from: [places[1]]) == nil)
  }

  /// `everyErrorHelpsTheUser()` fails if a message is missing, or looks like another one.
  @Test func everyErrorHelpsTheUser() {
    ErrorMessages.check([PlaybackError.noDecoder, PlaybackError.refused(code: -11_800)])
  }
}
