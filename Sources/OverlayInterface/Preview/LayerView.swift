// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import QuartzCore
import SwiftUI

/// `LayerView` puts a layer into the window.
///
/// ## Purpose
///
/// SwiftUI has no view for the layers of Metal. This is the only part of the preview that is not
/// the same on the Mac and on an iPad.
struct LayerView {
  /// `layer` is what is seen.
  ///
  /// `CALayer`. It fills the view. It cannot be in two views at the same time.
  let layer: CALayer
}

#if os(macOS)
  extension LayerView: NSViewRepresentable {
    /// `makeNSView(context:)` creates the view.
    ///
    /// - Parameter context: `Context`. Not needed.
    /// - Returns: `NSView`. macOS keeps the layer as large as the view.
    func makeNSView(context: Context) -> NSView {
      let view = NSView()
      view.layer = layer
      view.wantsLayer = true
      return view
    }

    /// `updateNSView(_:context:)` has nothing to do, because the layer never changes.
    ///
    /// - Parameters:
    ///   - view: `NSView`. The view.
    ///   - context: `Context`. Not needed.
    func updateNSView(_ view: NSView, context: Context) {}
  }
#else
  extension LayerView: UIViewRepresentable {
    /// `Frame` keeps the layer as large as the view.
    ///
    /// ## Purpose
    ///
    /// iPadOS only does this for the layer that it has made itself.
    final class Frame: UIView {
      /// `layoutSubviews()` is called when the size of the view has changed.
      override func layoutSubviews() {
        super.layoutSubviews()
        for layer in layer.sublayers ?? [] { layer.frame = bounds }
      }
    }

    /// `makeUIView(context:)` creates the view.
    ///
    /// - Parameter context: `Context`. Not needed.
    /// - Returns: `Frame`. The layer is in it.
    func makeUIView(context: Context) -> Frame {
      let view = Frame()
      view.layer.addSublayer(layer)
      return view
    }

    /// `updateUIView(_:context:)` has nothing to do, because the layer never changes.
    ///
    /// - Parameters:
    ///   - view: `Frame`. The view.
    ///   - context: `Context`. Not needed.
    func updateUIView(_ view: Frame, context: Context) {}
  }
#endif
