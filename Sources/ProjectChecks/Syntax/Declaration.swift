// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `Declaration` is one thing that a Swift file declares, such as a type, a method or a property.
///
/// ## Purpose
///
/// Holds what the rules need to judge if the thing is documented and used.
struct Declaration: Sendable {
  /// `Kind` is the sort of thing that is declared.
  ///
  /// ## Purpose
  ///
  /// Decides which documentation is required.
  enum Kind: Sendable {
    /// `actor` is a type that protects its data from other threads.
    case actor

    /// `associatedType` is a type that a protocol leaves open.
    case associatedType

    /// `class` is a type with identity.
    case `class`

    /// `deinitializer` runs when an object disappears.
    case deinitializer

    /// `enumeration` is a type with a fixed set of cases.
    case enumeration

    /// `enumerationCase` is one of those cases.
    case enumerationCase

    /// `extension` adds members to a type.
    case `extension`

    /// `function` is a function, a method or an operator.
    case function

    /// `initializer` creates a value or an object.
    case initializer

    /// `property` is a constant or a variable.
    case property

    /// `protocol` is a set of requirements.
    case `protocol`

    /// `structure` is a type that is copied.
    case structure

    /// `subscript` gives access with square brackets.
    case `subscript`

    /// `typeAlias` is another name for a type.
    case typeAlias
  }

  /// `Parameter` is one value that a function, an initializer, a subscript or a case takes.
  ///
  /// ## Purpose
  ///
  /// Is compared with the documentation, where each parameter needs its own line.
  struct Parameter: Sendable, Equatable {
    /// `label` is the word that a caller writes.
    ///
    /// `String`. An underscore if the caller writes nothing.
    let label: String

    /// `name` is the word that the code and the documentation use.
    ///
    /// `String?`. `nil` for a value in a case without a name.
    let name: String?

    /// `type` is the declared type.
    ///
    /// `String`. Written with single spaces and without attributes such as `@escaping`.
    let type: String
  }

  /// `kind` tells what sort of thing this is.
  ///
  /// `Kind`. Set when the declaration is found.
  let kind: Kind

  /// `name` is the name without labels.
  ///
  /// `String`. For an extension, the name of the type that it extends.
  let name: String

  /// `position` is where the name stands.
  ///
  /// `SourcePosition`. Findings about the declaration point here.
  let position: SourcePosition

  /// `documentation` holds the documentation directly above the declaration.
  ///
  /// `[String]`. One text for each line, without the three slashes. Empty if there is none.
  var documentation: [String] = []

  /// `attributes` holds the names of the attributes.
  ///
  /// `[String]`. Without the at sign, such as `main`.
  var attributes: [String] = []

  /// `modifiers` holds the words in front of the declaration.
  ///
  /// `[String]`. Such as `private` and `static`.
  var modifiers: [String] = []

  /// `parameters` holds the parameters in their order.
  ///
  /// `[Parameter]`. Empty if there are none.
  var parameters: [Parameter] = []

  /// `type` is what the declaration contains or returns.
  ///
  /// `String?`. The type of a property, the result of a function, or the target of a type alias.
  /// `nil` if the code does not state it.
  var type: String?

  /// `thrownType` is the type of the errors that can be thrown.
  ///
  /// `String?`. `any Error` if the code does not name a type, and `nil` if nothing is thrown.
  var thrownType: String?

  /// `inheritedTypes` holds the superclass and the protocols.
  ///
  /// `[String]`. In the order they are written.
  var inheritedTypes: [String] = []

  /// `members` holds what is declared inside a type or an extension.
  ///
  /// `[Declaration]`. Empty for everything else.
  var members: [Declaration] = []

  /// `extent` is the range of code that belongs to the declaration.
  ///
  /// `Range<Int>`. Places in ``SwiftFile/code``.
  var extent = 0..<0

  /// `fullName` is the name with its labels.
  ///
  /// `String`. Such as `convert(_:limit:)`, which is how documentation names a method.
  var fullName: String {
    let labels = parameters.map { $0.label + ":" }.joined()
    return switch kind {
    case .function, .initializer, .subscript: "\(name)(\(labels))"
    case .enumerationCase where !parameters.isEmpty: "\(name)(\(labels))"
    default: name
    }
  }
}
