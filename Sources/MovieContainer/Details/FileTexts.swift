// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `FileTexts` holds the texts that describe a video.
///
/// ## Purpose
///
/// Camera makers write the same facts in several ways and with different names. Here all of them
/// look the same, so nobody else has to know the ways.
struct FileTexts {
  /// `texts` holds every text with its name.
  ///
  /// `[(name: String, content: ByteView)]`. In the order of the file. A name can occur twice.
  private var texts: [(name: String, content: ByteView)] = []

  /// `init(_:)` finds all texts in the index of a video.
  ///
  /// - Parameter index: `[Box]`. The content of the box `moov`. Anything unexpected in the texts is
  ///   left out, because camera makers put there whatever they want.
  init(_ index: [Box]) {
    let user = index["udta"]?.boxes() ?? []
    texts = user.map { ($0.type.description, Self.text(in: $0.content)) }
    for list in [index["meta"], user["meta"]] {
      texts += list.map(Self.items) ?? []
    }
  }

  /// `first(of:as:)` finds a fact that can be written with different names.
  ///
  /// - Parameters:
  ///   - names: `[String]`. The names to look for. The most reliable one is first.
  ///   - convert: `(String) -> Value?`. Gives `nil` if the text is not what it should be.
  /// - Returns: `Value?`. From the first text that can be converted. `nil` if there is none.
  func first<Value>(of names: [String], as convert: (String) -> Value?) -> Value? {
    for name in names {
      for text in texts where text.name == name {
        if let value = convert(text.content.text) { return value }
      }
    }
    return nil
  }

  /// `text(in:)` finds the text in a box as most cameras write it.
  ///
  /// - Parameter content: `ByteView`. Starts with the length and the language of the text. Some
  ///   programs leave both out.
  /// - Returns: `ByteView`. The text alone.
  private static func text(in content: ByteView) -> ByteView {
    guard let length = try? content.number(at: 0, as: UInt16.self),
      let text = try? content.part(at: 4, count: Int(length))
    else { return content }
    return text
  }

  /// `items(in:)` finds the texts in a list as Apple's programs write it.
  ///
  /// - Parameter list: `ByteView`. The content of the box `meta`. In MP4 files it starts with a
  ///   version, which is zero, and in MOV files it does not.
  /// - Returns: `[(name: String, content: ByteView)]`. Some of them can hold numbers or pictures
  ///   instead, but none of those that we look for.
  private static func items(in list: ByteView) -> [(name: String, content: ByteView)] {
    let hasVersion = (try? list.number(at: 0, as: UInt32.self)) == 0
    let boxes = (hasVersion ? try? list.rest(from: 4) : list)?.boxes() ?? []
    let names = (try? boxes["keys"]?.rest(from: 8))?.boxes().map(\.content.text) ?? []
    return (boxes["ilst"]?.boxes() ?? []).compactMap { item in
      guard let data = item.content.boxes()["data"], let text = try? data.rest(from: 8) else {
        return nil
      }
      let number = Int(item.type.number) - 1
      return (names.indices.contains(number) ? names[number] : item.type.description, text)
    }
  }
}

extension ByteView {
  /// `text` is this part of a file as text.
  ///
  /// `String`. In UTF-8, up to the first zero. Not more than a thousand bytes, because no name is
  /// longer.
  fileprivate var text: String {
    let bytes = try? numbers(at: 0, count: min(count, 1000), as: UInt8.self)
    return String(decoding: (bytes ?? []).prefix { $0 != 0 }, as: UTF8.self)
  }
}
