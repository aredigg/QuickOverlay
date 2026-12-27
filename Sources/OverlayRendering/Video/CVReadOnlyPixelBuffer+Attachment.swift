// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import CoreVideo

/// This extension reads what a decoder has written on its pictures.
extension CVReadOnlyPixelBuffer {
  /// `attachment(_:)` reads a single attachment.
  ///
  /// Apple's `attachments` knows the same. But it turns everything into types of Swift, and that
  /// takes ten times as long. This is done for each picture of a video.
  ///
  /// - Parameter name: `CFString`. What Core Video calls it.
  /// - Returns: `CFTypeRef?`. As Core Video stores it. `nil` if there is none.
  public func attachment(_ name: CFString) -> CFTypeRef? {
    var value: CFTypeRef?
    withUnsafeBuffer { value = CVBufferCopyAttachment($0, name, nil) }
    return value
  }
}
