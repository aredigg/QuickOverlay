// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
public import Foundation
public import MovieContainer
import OverlayFoundation
public import Telemetry

/// `PlayableRecording` is a recording in the form that Apple's player needs.
///
/// ## Purpose
///
/// The player shows one file. Here, all files of a recording are put into one sequence, at exactly
/// the times that the rest of the app uses. Nothing is copied or converted for this.
///
/// The player hands over every picture to ``PictureReceiver``, as it is stored: in its own size,
/// not turned, and not cropped. So the files of a recording can even have pictures of different
/// sizes.
public struct PlayableRecording {
  /// `times` tells when each picture appears.
  ///
  /// `PictureTimes`. In the whole recording.
  public let times: PictureTimes

  /// `recording` knows where each picture is stored.
  ///
  /// `JoinedVideo`. The recording as the rest of the app uses it.
  let recording: JoinedVideo

  /// `framings` tells how the pictures of each file are shown.
  ///
  /// `[(end: Int, framing: PictureFraming)]`. In the order of the files. Each one is valid for the
  /// pictures before the place `end` in the list of all pictures.
  let framings: [(end: Int, framing: PictureFraming)]

  /// `sequence` holds all files, one after the other.
  ///
  /// `AVComposition`. With pictures and sound.
  let sequence: AVComposition

  /// `delivery` makes macOS hand over every picture to ``PictureReceiver``.
  ///
  /// `AVVideoComposition`. It follows the times of the pictures, whatever their rhythm is.
  let delivery: AVVideoComposition

  /// `init(_:from:)` prepares a recording, on another thread than that of the interface.
  ///
  /// If a video begins with a pause, its first picture is seen from the start.
  ///
  /// - Parameters:
  ///   - recording: `JoinedVideo`. The recording. The result is `nil` if it has no pictures.
  ///   - places: `[URL]`. Where the files are, in the order of the recording. The app must have the
  ///     right to read them as long as they are played.
  /// - Throws: `PlaybackError`. If macOS cannot play one of the files.
  @concurrent public init?(
    _ recording: JoinedVideo, from places: [URL]
  ) async throws(PlaybackError) {
    let sequence = AVMutableComposition()
    guard let times = await recording.pictureTimes(),
      let format = recording.parts.lazy.compactMap(\.video.pictures?.picture).first,
      let pictures = sequence.addMutableTrack(
        withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
    else { return nil }
    var framings: [(end: Int, framing: PictureFraming)] = []
    do {
      for (part, place) in zip(recording.parts, places) {
        let end = part.start.advanced(by: part.video.length)
        try await Self.add(
          place, during: CMTimeRange(start: CMTime(part.start), end: CMTime(end)), to: pictures,
          in: sequence)
        let last = times.index(at: end.advanced(by: .nanoseconds(-1)))
        framings.append((last + 1, part.video.pictures?.picture?.framing ?? .whole))
      }
    } catch {
      throw PlaybackError(error)
    }
    Self.hold(times[0], in: pictures)
    var plan = AVVideoComposition.Configuration()
    plan.customVideoCompositorClass = PictureReceiver.self
    plan.instructions = [NumberedPictures(times, in: pictures.trackID)]
    plan.renderSize = CGSize(width: format.width, height: format.height)
    plan.frameDuration = CMTime(value: 1, timescale: 600)
    plan.sourceTrackIDForFrameTiming = pictures.trackID
    self.times = times
    self.recording = recording
    self.framings = framings
    self.sequence = sequence
    delivery = AVVideoComposition(configuration: plan)
  }

  /// `add(_:during:to:in:)` puts a file into the sequence.
  ///
  /// The sound is not longer than the pictures. Otherwise it would move the sound of the next file.
  ///
  /// - Parameters:
  ///   - place: `URL`. Where the file is.
  ///   - time: `CMTimeRange`. When it is shown.
  ///   - pictures: `AVMutableCompositionTrack`. Gets the pictures.
  ///   - sequence: `AVMutableComposition`. Gets the sound.
  /// - Throws: `any Error`. If macOS cannot read the file, or has no decoder for the pictures.
  private static func add(
    _ place: URL, during time: CMTimeRange, to pictures: AVMutableCompositionTrack,
    in sequence: AVMutableComposition
  ) async throws {
    let file = AVURLAsset(url: place, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    let whole = CMTimeRange(start: .zero, duration: time.duration)
    guard let source = try await file.loadTracks(withMediaType: .video).first,
      try await source.load(.isDecodable)
    else { throw PlaybackError.noDecoder }
    let range = try await source.load(.timeRange).intersection(whole)
    try pictures.insertTimeRange(range, of: source, at: time.start + range.start)
    for sound in try await file.loadTracks(withMediaType: .audio) {
      let (isEnabled, range) = try await sound.load(.isEnabled, .timeRange)
      guard isEnabled else { continue }
      let part = range.intersection(whole)
      try await track(for: sound, from: time.start, in: sequence)?
        .insertTimeRange(part, of: sound, at: time.start + part.start)
    }
    withExtendedLifetime(file) {}
  }

  /// `track(for:from:in:)` finds a place for a sound.
  ///
  /// The player needs the least work if sounds of the same kind follow each other on one track.
  ///
  /// - Parameters:
  ///   - sound: `AVAssetTrack`. The sound of a file.
  ///   - start: `CMTime`. When it starts.
  ///   - sequence: `AVMutableComposition`. All files.
  /// - Returns: `AVMutableCompositionTrack?`. A track that is free from then on. `nil` if there
  ///   cannot be more tracks.
  /// - Throws: `any Error`. If macOS cannot read the file.
  private static func track(
    for sound: AVAssetTrack, from start: CMTime, in sequence: AVMutableComposition
  ) async throws -> AVMutableCompositionTrack? {
    let format = try await sound.load(.formatDescriptions).first
    for track in sequence.tracks(withMediaType: .audio) where track.timeRange.end <= start {
      if try await track.load(.formatDescriptions).first == format { return track }
    }
    return sequence.addMutableTrack(
      withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
  }

  /// `hold(_:in:)` shows the first picture from the start.
  ///
  /// The pause before it is cut out, and the picture is played as much slower. A millionth of a
  /// second is left out at both of its ends, because its neighbors begin at rounded times.
  ///
  /// - Parameters:
  ///   - first: `Range<VideoTime>`. When the first picture is seen. Nothing happens if this is from
  ///     the start.
  ///   - pictures: `AVMutableCompositionTrack`. All pictures.
  private static func hold(_ first: Range<VideoTime>, in pictures: AVMutableCompositionTrack) {
    let pause = CMTimeRange(start: .zero, end: CMTime(first.lowerBound) + .microsecond)
    let length = CMTime(first.upperBound) - .microsecond - pause.end
    guard pause.duration > .microsecond, length > .zero else { return }
    pictures.removeTimeRange(pause)
    pictures.scaleTimeRange(
      CMTimeRange(start: .zero, duration: length), toDuration: pause.duration + length)
  }
}
