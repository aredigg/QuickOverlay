// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CryptoKit
public import Foundation

/// `ByteView` is a part of a file that is held in memory.
///
/// ## Purpose
///
/// Files can be damaged, or made to cause harm. Every place and every length is checked here, so no
/// reader of a file format can crash the app by trusting what a file says.
///
/// Parts of a part share the same memory, so nothing is copied.
public struct ByteView: Sendable {
  /// `position` is where this part starts in the file.
  ///
  /// `Int`. In bytes. Only used to tell where something is wrong.
  public let position: Int

  /// `count` is the length of this part.
  ///
  /// `Int`. In bytes.
  public let count: Int

  /// `memory` holds this part, and often much more.
  ///
  /// `[UInt8]`. Shared by all parts of it.
  @usableFromInline let memory: [UInt8]

  /// `start` is where this part starts in the memory.
  ///
  /// `Int`. In bytes.
  @usableFromInline let start: Int

  /// `init(_:position:)` looks at bytes that were read from a file.
  ///
  /// - Parameters:
  ///   - bytes: `[UInt8]`. What was read.
  ///   - position: `Int`. Where it was in the file.
  public init(_ bytes: [UInt8], position: Int = 0) {
    self.init(memory: bytes, start: 0, count: bytes.count, position: position)
  }

  /// `init(memory:start:count:position:)` looks at a part of the memory, which must exist.
  ///
  /// - Parameters:
  ///   - memory: `[UInt8]`. What was read.
  ///   - start: `Int`. Where the part starts in the memory.
  ///   - count: `Int`. Its length in bytes.
  ///   - position: `Int`. Where it starts in the file.
  private init(memory: [UInt8], start: Int, count: Int, position: Int) {
    self.memory = memory
    self.start = start
    self.count = count
    self.position = position
  }

  /// `part(at:count:)` looks at a part of this part.
  ///
  /// - Parameters:
  ///   - offset: `Int`. Where it starts, counted from the start of this part.
  ///   - count: `Int`. Its length in bytes.
  /// - Returns: `ByteView`. Knows its own place in the file.
  /// - Throws: `FileError`. `damaged` if it is not completely inside of this part.
  public func part(at offset: Int, count: Int) throws(FileError) -> ByteView {
    guard offset >= 0, count >= 0, count <= self.count - offset else {
      throw damage(at: offset)
    }
    return ByteView(
      memory: memory, start: start + offset, count: count, position: position + offset)
  }

  /// `rest(from:)` looks at everything after a place.
  ///
  /// - Parameter offset: `Int`. Where it starts, counted from the start of this part.
  /// - Returns: `ByteView`. Empty if the place is the end.
  /// - Throws: `FileError`. `damaged` if the place is outside of this part.
  public func rest(from offset: Int) throws(FileError) -> ByteView {
    guard offset >= 0 else { throw damage(at: offset) }
    return try part(at: offset, count: count - offset)
  }

  /// `number(at:as:_:)` reads a whole number.
  ///
  /// - Parameters:
  ///   - offset: `Int`. Where it starts, counted from the start of this part. Any place is allowed.
  ///   - type: `Number.Type`. Decides how many bytes are read, and if there is a sign.
  ///   - order: `ByteOrder`. Which byte is first. The most significant one if it is left out.
  /// - Returns: `Number`. The number.
  /// - Throws: `FileError`. `damaged` if it is not completely inside of this part.
  @inlinable
  public func number<Number: FixedWidthInteger & ConvertibleFromBytes>(
    at offset: Int, as type: Number.Type, _ order: ByteOrder = .bigEndian
  ) throws(FileError) -> Number {
    guard offset >= 0, offset <= count - MemoryLayout<Number>.size else {
      throw damage(at: offset)
    }
    return memory.span.bytes.load(fromByteOffset: start + offset, as: type, order)
  }

  /// `numbers(at:count:as:_:)` reads a row of whole numbers.
  ///
  /// This is several times faster than reading them one by one.
  ///
  /// - Parameters:
  ///   - offset: `Int`. Where the first one starts, counted from the start of this part.
  ///   - count: `Int`. How many there are.
  ///   - type: `Number.Type`. Decides how many bytes each one has, and if there is a sign.
  ///   - order: `ByteOrder`. Which byte is first. The most significant one if it is left out.
  /// - Returns: `[Number]`. All numbers. They need the same memory as in the file.
  /// - Throws: `FileError`. `damaged` if they are not completely inside of this part.
  @inlinable
  public func numbers<Number: FixedWidthInteger & ConvertibleFromBytes>(
    at offset: Int, count: Int, as type: Number.Type, _ order: ByteOrder = .bigEndian
  ) throws(FileError) -> [Number] {
    let size = MemoryLayout<Number>.size
    guard offset >= 0, offset <= self.count, count >= 0, count <= (self.count - offset) / size
    else { throw damage(at: offset) }
    let bytes = memory.span.bytes
    let first = start + offset
    return [Number](capacity: count) { numbers in
      for index in 0..<count {
        numbers.append(bytes.load(fromByteOffset: first + index * size, as: type, order))
      }
    }
  }

  /// `code(at:)` reads a name of four characters.
  ///
  /// - Parameter offset: `Int`. Where it starts, counted from the start of this part.
  /// - Returns: `FourCharacterCode`. The name.
  /// - Throws: `FileError`. `damaged` if it is not completely inside of this part.
  public func code(at offset: Int) throws(FileError) -> FourCharacterCode {
    FourCharacterCode(try number(at: offset, as: UInt32.self))
  }

  /// `fingerprint` is a short value that stands for this content.
  ///
  /// `Data`. 32 bytes, calculated with SHA-256. The same bytes always give the same value, wherever
  /// they are. Nobody knows two different contents with the same one.
  public var fingerprint: Data {
    Data(SHA256.hash(bytes: memory.span.bytes.extracting(start..<start + count)))
  }

  /// `damage(at:)` describes a place where something does not fit with the rest.
  ///
  /// - Parameter offset: `Int`. Counted from the start of this part. Any number is allowed.
  /// - Returns: `FileError`. Names a place in this part, or its start or end if the number is
  ///   outside.
  public func damage(at offset: Int = 0) -> FileError {
    .damaged(position: position + min(max(offset, 0), count))
  }
}
