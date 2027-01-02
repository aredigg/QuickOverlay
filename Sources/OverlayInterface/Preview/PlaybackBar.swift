// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// `PlaybackBar` has the buttons that play a video.
///
/// ## Purpose
///
/// Everything here can also be done with keys. The bar is below the video, never on it, because
/// overlays are often at the lower edge.
struct PlaybackBar: View {
  /// `playback` does the work.
  ///
  /// `Playback`. The view follows it.
  private let playback: Playback

  /// `init(_:)` creates the bar.
  ///
  /// - Parameter playback: `Playback`. Does the work.
  init(_ playback: Playback) {
    self.playback = playback
  }

  /// `body` is one row: buttons, the slider with the time, and the speed.
  ///
  /// `some View`. Dimmed if there is nothing to play. A sign appears before the speed if the
  /// telemetry is not there yet.
  var body: some View {
    HStack(spacing: 16) {
      HStack(spacing: 8) {
        button(.previousFrame, "backward.frame.fill") { playback.step(by: -1) }
          .buttonRepeatBehavior(.enabled)
        button(
          playback.isPlaying ? .pause : .play, playback.isPlaying ? "pause.fill" : "play.fill",
          action: playback.toggle
        )
        .imageScale(.large)
        .frame(width: 24)
        button(.nextFrame, "forward.frame.fill") { playback.step(by: 1) }
          .buttonRepeatBehavior(.enabled)
      }
      .labelStyle(.iconOnly)
      .buttonStyle(.borderless)
      HStack {
        PositionText(playback)
        PositionSlider(playback)
        Text(verbatim: playback.end.clockText(withHours: playback.isLong))
          .foregroundStyle(.secondary)
      }
      .monospacedDigit()
      TelemetrySign(playback.telemetry)
      speed
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
    .disabled(!playback.isPossible)
  }

  /// `button(_:_:action:)` is a button with a symbol.
  ///
  /// - Parameters:
  ///   - title: `LocalizedStringResource`. What it does. Seen when the mouse rests on it, and read
  ///     by VoiceOver.
  ///   - symbol: `String`. The name of the symbol.
  ///   - action: `() -> Void`. What happens.
  /// - Returns: `some View`. The button.
  private func button(
    _ title: LocalizedStringResource, _ symbol: String, action: @escaping () -> Void
  ) -> some View {
    Button(title, systemImage: symbol, action: action).help(title)
  }

  /// `speed` lets the user choose how fast the video is played.
  ///
  /// `some View`. Shows the present speed while the video is played.
  private var speed: some View {
    Menu {
      Picker(.speed, selection: chosenSpeed) {
        ForEach(Playback.speeds, id: \.self) { Text(verbatim: Playback.name(of: $0)) }
      }
      .pickerStyle(.inline)
    } label: {
      Text(verbatim: Playback.name(of: playback.isPlaying ? playback.speed : playback.chosenSpeed))
        .monospacedDigit()
    }
    .menuStyle(.borderlessButton)
    .fixedSize()
    .accessibilityLabel(Text(.speed))
  }

  /// `chosenSpeed` connects the menu with the playback.
  ///
  /// `Binding<Double>`. Choosing a speed changes it at once.
  private var chosenSpeed: Binding<Double> {
    Binding {
      playback.chosenSpeed
    } set: {
      playback.changeSpeed(to: $0)
    }
  }
}
