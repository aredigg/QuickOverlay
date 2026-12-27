// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Metal

/// `SurfaceStore` keeps the memory of a decoder ready for the graphics processor.
///
/// ## Purpose
///
/// A decoder writes its pictures into about thirty surfaces in turn. This is what Apple calls
/// memory that several processors share. Letting the graphics processor read one takes longer than
/// everything else that is done for a picture, so it is done only once for each.
///
/// What a surface shows changes all the time, but this does not matter here. Who draws a picture
/// must hold on to it, so that the decoder does not write into its surface meanwhile.
struct SurfaceStore {
  /// `Prepared` is a surface that the graphics processor can read.
  ///
  /// ## Purpose
  ///
  /// Tells when the surface was needed last, so that it does not stay for ever.
  private struct Prepared {
    /// `surface` is the number that macOS has given to the surface.
    ///
    /// `UInt32`. No other surface gets it, because the textures hold on to this one.
    let surface: UInt32

    /// `textures` are the parts of the surface.
    ///
    /// `[any MTLTexture]`. The brightness, and then the tints.
    let textures: [any MTLTexture]

    /// `lastUse` is when a picture was drawn from the surface.
    ///
    /// `Duration`. How old the store was then.
    var lastUse: Duration
  }

  /// `device` is where the textures belong to.
  ///
  /// `any MTLDevice`. The graphics processor that draws.
  private let device: any MTLDevice

  /// `prepared` holds the surfaces that were used last.
  ///
  /// `[Prepared]`. With some dozens, nothing is faster than looking at all of them.
  private var prepared: [Prepared] = []

  /// `age` tells for how long the store has existed.
  ///
  /// `() -> Duration`. On the clock that the store has received.
  private let age: () -> Duration

  /// `init(on:clock:)` creates an empty store.
  ///
  /// - Parameters:
  ///   - device: `any MTLDevice`. The graphics processor that draws.
  ///   - clock: `some Clock<Duration>`. Tells when a surface was used. It is that of the Mac if it
  ///     is left out.
  init(on device: any MTLDevice, clock: some Clock<Duration> = .continuous) {
    self.device = device
    let start = clock.now
    age = { start.duration(to: clock.now) }
  }

  /// `textures(of:)` lets the graphics processor read a picture.
  ///
  /// Surfaces that were not used for a second are let go. A decoder does the same with its own, for
  /// example after a jump, and takes new ones later.
  ///
  /// - Parameter video: `VideoPicture`. The next picture that is drawn.
  /// - Returns: `[any MTLTexture]`. The brightness, and then the tints. Whoever draws with them
  ///   must hold on to them, and to the picture.
  /// - Throws: `RenderingError`. If there is not enough memory.
  mutating func textures(of video: VideoPicture) throws(RenderingError) -> [any MTLTexture] {
    let now = age()
    prepared.removeAll { $0.lastUse < now - .seconds(1) }
    if let place = prepared.firstIndex(where: { $0.surface == video.surface }) {
      prepared[place].lastUse = now
      return prepared[place].textures
    }
    let textures = try video.textures(on: device)
    prepared.append(Prepared(surface: video.surface, textures: textures, lastUse: now))
    return textures
  }

  /// `empty()` lets go of all surfaces.
  ///
  /// The decoder can only give their memory back to macOS if nobody else holds it.
  mutating func empty() {
    prepared = []
  }
}
