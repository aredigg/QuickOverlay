// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import CoreTransferable
public import OverlayModel
import UniformTypeIdentifiers

extension ItemTemplate: Transferable {
  /// `transferRepresentation` is how an item of the library is dragged.
  ///
  /// `some TransferRepresentation`. Other apps do not see it, because they could do nothing with
  /// it.
  public static var transferRepresentation: some TransferRepresentation {
    CodableRepresentation(contentType: UTType(exportedAs: "com.jackalworks.quickoverlay.item"))
      .visibility(.ownProcess)
  }
}
