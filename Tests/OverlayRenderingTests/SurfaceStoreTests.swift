// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreVideo
import IOSurface
import Metal
import MovieContainer
import TestSupport
import Testing

@testable import OverlayRendering

/// `SurfaceStoreTests` guards the memory that a decoder and the graphics processor share.
@Suite struct SurfaceStoreTests {
  /// `picture(brightness:)` makes a picture in memory of its own.
  ///
  /// - Parameter brightness: `Double`. The same everywhere. 0 is black and 1 is white.
  /// - Returns: `CVReadOnlyPixelBuffer`. It has 16 × 16 pixels.
  /// - Throws: `any Error`. If there is not enough memory.
  private func picture(brightness: Double = 0) throws -> CVReadOnlyPixelBuffer {
    try TestFootage().picture(width: 16, height: 16) { _, _ in brightness }
  }

  /// `memoryIsOnlyPreparedOnce()` fails if playing a video needs much more power than necessary.
  ///
  /// A decoder writes its pictures into the same memory again and again. Letting the graphics
  /// processor read it takes longer than everything else that is done for a picture.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func memoryIsOnlyPreparedOnce() async throws {
    let clock = StandingClock()
    var store = SurfaceStore(on: try await GraphicsProcessor().device, clock: clock)
    let videos = try (0..<30).map { _ in try VideoPicture(picture(), framing: .whole) }
    let first = try videos.map { try store.textures(of: $0) }
    #expect(Set(first.joined().map { ObjectIdentifier($0) }).count == 60)
    for turn in 1...5 {
      clock.advance(by: .milliseconds(500))
      for (video, expected) in zip(videos, first) {
        let found = try store.textures(of: video)
        #expect(
          found.map { ObjectIdentifier($0) } == expected.map { ObjectIdentifier($0) }, "\(turn)")
      }
    }
  }

  /// `newMemoryIsNotMistakenForOldMemory()` fails if a video shows pictures that were seen before.
  ///
  /// macOS gives every memory a number, and uses the numbers of old memory again.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func newMemoryIsNotMistakenForOldMemory() async throws {
    var store = SurfaceStore(on: try await GraphicsProcessor().device)
    for turn in 0..<200 {
      let video = try VideoPicture(picture(brightness: Double(turn) / 200), framing: .whole)
      var stored: UInt8 = 0
      unsafe try store.textures(of: video)[0].getBytes(
        &stored, bytesPerRow: 16, from: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0)
      #expect(stored == UInt8((16 + 219 * Double(turn) / 200).rounded()), "\(turn)")
    }
  }

  /// `unusedMemoryIsLetGo()` fails if the app needs more and more memory during a long video.
  ///
  /// After a jump, a decoder often takes new memory. The old one is never seen again.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func unusedMemoryIsLetGo() async throws {
    let clock = StandingClock()
    var store = SurfaceStore(on: try await GraphicsProcessor().device, clock: clock)
    weak var old: IOSurface?
    do {
      let picture = try picture()
      picture.withUnsafeBackingIOSurfaceIfPresent { old = $0 }
      _ = try store.textures(of: VideoPicture(picture, framing: .whole))
    }
    let video = try VideoPicture(picture(), framing: .whole)
    clock.advance(by: .milliseconds(500))
    let first = try store.textures(of: video)
    for (step, isKept) in [(400, true), (200, false), (900, false)] {
      clock.advance(by: .milliseconds(step))
      #expect(try store.textures(of: video)[0] === first[0], "\(step)")
      #expect((old != nil) == isKept, "\(step)")
    }
    clock.advance(by: .milliseconds(1100))
    #expect(try store.textures(of: video)[0] !== first[0])
  }

  /// `nothingIsKeptDuringARest()` fails if a video that stands still needs as much memory as one
  /// that is played.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func nothingIsKeptDuringARest() async throws {
    var store = SurfaceStore(on: try await GraphicsProcessor().device)
    weak var old: IOSurface?
    do {
      let picture = try picture()
      picture.withUnsafeBackingIOSurfaceIfPresent { old = $0 }
      _ = try store.textures(of: VideoPicture(picture, framing: .whole))
    }
    #expect(old != nil)
    store.empty()
    #expect(old == nil)
  }
}
