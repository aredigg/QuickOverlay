// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `DocumentationComment` is the documentation of one declaration, taken apart.
///
/// ## Purpose
///
/// Turns text into the parts that ``DocumentationRule`` compares with the code.
struct DocumentationComment {
  /// `Part` is the part of the documentation that the next line belongs to.
  ///
  /// ## Purpose
  ///
  /// Lets a description continue over several lines.
  private enum Part {
    /// `nothing` means that the next line starts a new paragraph.
    case nothing

    /// `paragraph` means that the last paragraph continues.
    case paragraph

    /// `parameter(_:)` means that the description of a parameter continues.
    ///
    /// `String`. The name of the parameter.
    case parameter(String)

    /// `result` means that the description of the result continues.
    case result

    /// `failure` means that the description of the errors continues.
    case failure

    /// `otherItem` means that a list item of no interest continues.
    case otherItem
  }

  /// `paragraphs` holds the ordinary text.
  ///
  /// `[String]`. One line for each paragraph, without lists and headings.
  private var paragraphs: [String] = []

  /// `hasPurpose` tells if the section about the purpose has text.
  ///
  /// `Bool`. `false` if only the heading is there.
  private(set) var hasPurpose = false

  /// `parameters` holds the description of each parameter.
  ///
  /// `[String: String]`. The key is the name of the parameter.
  private(set) var parameters: [String: String] = [:]

  /// `result` is the description of what is returned.
  ///
  /// `String?`. `nil` if it is missing.
  private(set) var result: String?

  /// `failure` is the description of the errors that are thrown.
  ///
  /// `String?`. `nil` if it is missing.
  private(set) var failure: String?

  /// `init(lines:)` takes documentation apart.
  ///
  /// - Parameter lines: `[String]`. The lines without their three slashes.
  init(lines: [String]) {
    var part = Part.nothing
    var isPurpose = false
    for line in lines {
      let text = String(line.drop { $0 == " " })
      if text.isEmpty {
        part = .nothing
      } else if text.hasPrefix("#") {
        isPurpose = text == "## Purpose"
        part = .nothing
      } else if text.hasPrefix("- ") {
        part = addItem(text.dropFirst(2), isNested: line.hasPrefix("   "))
      } else {
        hasPurpose = hasPurpose || isPurpose
        part = add(text, to: part)
      }
    }
  }

  /// `summary` is the first paragraph.
  ///
  /// `String`. Empty if there is no text.
  var summary: String {
    paragraphs.first ?? ""
  }

  /// `statedType` is the type that has a paragraph of its own.
  ///
  /// `String?`. Without spaces, or `nil` if no paragraph starts with a type.
  var statedType: String? {
    paragraphs.lazy.compactMap(Self.leadingType).first
  }

  /// `leadingType(of:)` finds the type at the start of a description.
  ///
  /// - Parameter text: `String`. A description such as "`Double`. In meters."
  /// - Returns: `String?`. The type without spaces, or `nil` if the text does not start with a type
  ///   between backticks and a period.
  static func leadingType(of text: String) -> String? {
    let parts = text.split(separator: "`", maxSplits: 2, omittingEmptySubsequences: false)
    guard parts.count == 3, parts[0].isEmpty, parts[2].hasPrefix(".") else { return nil }
    return parts[1].filter { !$0.isWhitespace }
  }

  /// `addItem(_:isNested:)` adds the first line of a list item.
  ///
  /// - Parameters:
  ///   - text: `Substring`. The line without its dash.
  ///   - isNested: `Bool`. `true` if the item belongs to the list of parameters.
  /// - Returns: `Part`. What the next line belongs to.
  private mutating func addItem(_ text: Substring, isNested: Bool) -> Part {
    let parts = text.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
    guard parts.count == 2 else { return .otherItem }
    let description = String(parts[1].drop { $0 == " " })
    let title = String(parts[0])
    if isNested || title.hasPrefix("Parameter ") {
      let name = isNested ? title : String(title.dropFirst("Parameter ".count))
      parameters[name] = description
      return .parameter(name)
    }
    switch title {
    case "Returns":
      result = description
      return .result
    case "Throws":
      failure = description
      return .failure
    default:
      return .otherItem
    }
  }

  /// `add(_:to:)` adds a line that is not the start of a list item.
  ///
  /// - Parameters:
  ///   - text: `String`. The line without spaces in front.
  ///   - part: `Part`. What the line belongs to.
  /// - Returns: `Part`. What the next line belongs to.
  private mutating func add(_ text: String, to part: Part) -> Part {
    switch part {
    case .nothing:
      paragraphs.append(text)
      return .paragraph
    case .paragraph:
      paragraphs[paragraphs.count - 1] += " " + text
    case .parameter(let name):
      parameters[name, default: ""] += " " + text
    case .result:
      result = (result ?? "") + " " + text
    case .failure:
      failure = (failure ?? "") + " " + text
    case .otherItem:
      break
    }
    return part
  }
}
