// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `UnusedDeclarationRule` finds declarations that nothing uses.
///
/// ## Purpose
///
/// Code that is not needed is removed. The compiler does not tell when a method or a property is
/// never used. The rule compares names only: if two things share a name, use of one also protects
/// the other. Initializers, subscripts and operators are not judged.
struct UnusedDeclarationRule: ProjectRule {
  /// `Use` is one place where a name is used.
  ///
  /// ## Purpose
  ///
  /// Makes it possible to ignore a method that only calls itself.
  private struct Use {
    /// `file` is the file that uses the name.
    ///
    /// `Int`. A place in ``Project/files``.
    let file: Int

    /// `place` is where the name stands.
    ///
    /// `Int`. A place in ``SourceCode/code``.
    let place: Int

    /// `isTest` tells if the use is in a test.
    ///
    /// `Bool`. Uses in tests count only for public declarations.
    let isTest: Bool
  }

  /// `Surroundings` describes where a declaration stands.
  ///
  /// ## Purpose
  ///
  /// Carries what must be known about a type to judge its members.
  private struct Surroundings {
    /// `file` is the file with the declaration.
    ///
    /// `Int`. A place in ``Project/files``.
    let file: Int

    /// `type` is the type or the extension around the declaration.
    ///
    /// `Declaration?`. `nil` outside of types.
    var type: Declaration?

    /// `isPublic` tells if other modules can use that type.
    ///
    /// `Bool`. `false` outside of types.
    var isPublic = false
  }

  /// `systemAttributes` holds the attributes of code that is started by the system.
  ///
  /// `Set<String>`. The app itself, and tests.
  private static let systemAttributes: Set<String> = ["main", "Suite", "Test"]

  /// `requiredNames` holds the names that Apple's protocols ask for and call themselves.
  ///
  /// `[String: Set<String>]`. The key is the protocol. Protocols are added when they are needed.
  private static let requiredNames: [String: Set<String>] = [
    "AsyncMessage": ["Subject", "makeMessage", "name"],
    "AVVideoCompositing": [
      "anticipateRendering", "canConformColorOfSourceFrames", "renderContextChanged",
      "requiredPixelBufferAttributesForRenderContext", "sourcePixelBufferAttributes",
      "startRequest", "supportsHDRSourceFrames", "supportsWideColorSourceFrames",
    ],
    "AVVideoCompositionInstructionProtocol": [
      "containsTweening", "enablePostProcessing", "passthroughTrackID", "requiredSourceTrackIDs",
      "timeRange",
    ],
    "CAMetalDisplayLinkDelegate": ["metalDisplayLink"],
    "Clock": ["minimumResolution", "now", "sleep"],
    "Codable": ["CodingKeys"],
    "CustomStringConvertible": ["description"],
    "CustomTestStringConvertible": ["testDescription"], "Hashable": ["hash"],
    "LocalizedError": ["errorDescription", "failureReason", "recoverySuggestion"],
    "NSApplicationDelegate": [
      "applicationDidBecomeActive", "applicationShouldTerminate",
      "applicationSupportsSecureRestorableState",
      "applicationWillFinishLaunching",
    ],
    "NSDraggingInfo": [
      "animatesToDestination", "draggedImage", "draggedImageLocation", "draggingDestinationWindow",
      "draggingFormation", "draggingLocation", "draggingSequenceNumber", "draggingSource",
      "draggingSourceOperationMask", "enumerateDraggingItems", "numberOfValidItemsForDrop",
      "resetSpringLoading", "slideDraggedImage", "springLoadingHighlight",
    ],
    "NSViewRepresentable": ["makeNSView", "updateNSView"],
    "NSWindowDelegate": [
      "windowDidExitFullScreen", "windowDidFailToEnterFullScreen", "windowWillClose",
      "windowWillEnterFullScreen",
    ],
    "SuiteTrait": ["isRecursive"],
    "TestScoping": ["provideScope", "scopeProvider"],
    "Transferable": ["transferRepresentation"],
    "UIViewRepresentable": ["makeUIView", "updateUIView"],
    "View": ["body"],
  ]

  /// `listedTypes` holds the types that make every case of an enumeration reachable.
  ///
  /// `Set<String>`. Cases can be reached through a list or through their stored value.
  private static let listedTypes: Set<String> = [
    "CaseIterable", "Character", "Double", "Int", "Int8", "Int16", "Int32", "Int64", "String",
    "UInt8", "UInt16", "UInt32", "UInt64",
  ]

  /// `textMark` stands in front of names that are written in a text.
  ///
  /// `String`. A sign that no name can start with.
  private static let textMark = "\""

  /// `metalStages` holds the words that mark the functions that Swift can ask for by name.
  ///
  /// `Set<String>`. The name stands in a text, because Swift does not know Metal's functions.
  private static let metalStages: Set<String> = ["fragment", "kernel", "vertex"]

  /// `findings(in:)` looks for names that appear only where they are declared.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. One for each declaration without use.
  func findings(in project: Project) -> [Finding] {
    var uses: [String: [Use]] = [:]
    for (number, file) in project.files.enumerated() {
      for (name, place) in file.source.map(usedNames) ?? classes(namedIn: file) {
        uses[name, default: []].append(Use(file: number, place: place, isTest: file.isTest))
      }
    }
    let conformances = conformances(in: project)
    return project.files.indices.flatMap { index in
      unused(
        among: project.files[index].source?.declarations ?? [],
        surroundings: Surroundings(file: index),
        in: project, uses: uses, conformances: conformances
      )
    }
  }

  /// `usedNames(in:)` lists the names that a file uses.
  ///
  /// - Parameter file: `SourceCode`. The file to look at.
  /// - Returns: `[(name: String, place: Int)]`. Each name with its place in ``SourceCode/code``.
  ///   Labels in calls and Swift's own attributes are left out. Attributes of our own are types,
  ///   so they start with a capital letter. Texts are listed too, with a mark in front.
  private func usedNames(in file: SourceCode) -> [(name: String, place: Int)] {
    var brackets: [Character] = []
    return file.code.enumerated().compactMap { place, token in
      switch token.kind {
      case .attribute:
        let name = plainName(token.text)
        return name.first?.isUppercase == true ? (name, place) : nil
      case .text:
        return (Self.textMark + token.text.dropFirst().dropLast(), place)
      case .word, .escapedWord:
        let isLabel = brackets.last == "(" && isBeforeColon(place, in: file.code)
        return isLabel || file.declaredNames.contains(place)
          ? nil : (String(token.text.drop { $0 == "$" }), place)
      case .symbol:
        if let last = token.text.last, "([{".contains(last) {
          brackets.append(last)
        } else if let last = token.text.last, ")]}".contains(last) {
          _ = brackets.popLast()
        }
        return nil
      default:
        return nil
      }
    }
  }

  /// `classes(namedIn:)` lists the classes that macOS creates because the app's `Info.plist` names
  /// them.
  ///
  /// - Parameter file: `ProjectFile`. A file of any kind.
  /// - Returns: `[(name: String, place: Int)]`. Each class with a place of no meaning. Empty for
  ///   all other files.
  private func classes(namedIn file: ProjectFile) -> [(name: String, place: Int)] {
    guard file.fileExtension == "plist" else { return [] }
    return file.text.matches(of: /\$\(PRODUCT_MODULE_NAME\)\.(\w+)/).map { (String($0.1), 0) }
  }

  /// `isBeforeColon(_:in:)` tells if a name stands alone in front of a colon.
  ///
  /// - Parameters:
  ///   - place: `Int`. The place of the name.
  ///   - code: `[Token]`. The whole file without comments.
  /// - Returns: `Bool`. `true` between an opening parenthesis or a comma and a colon.
  private func isBeforeColon(_ place: Int, in code: [Token]) -> Bool {
    place > 0 && place + 1 < code.count
      && ["(", ","].contains(code[place - 1].text) && code[place + 1].text == ":"
  }

  /// `conformances(in:)` collects the protocols of each type, also from its extensions.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[String: Set<String>]`. The key is the type. Names stand without their module.
  private func conformances(in project: Project) -> [String: Set<String>] {
    var found: [String: Set<String>] = [:]
    var waiting = project.files.flatMap { $0.source?.declarations ?? [] }
    while let declaration = waiting.popLast() {
      let types = declaration.inheritedTypes.map(plainName)
      found[plainName(declaration.name), default: []].formUnion(types)
      waiting += declaration.members
    }
    return found
  }

  /// `plainName(_:)` removes the module and the generic part from a type or an attribute.
  ///
  /// - Parameter type: `String`. Such as `Swift::Array<Int>`.
  /// - Returns: `String`. Such as `Array`.
  private func plainName(_ type: String) -> String {
    String(type.prefix { $0 != "<" }.split { "@.: ".contains($0) }.last ?? "")
  }

  /// `unused(among:surroundings:in:uses:conformances:)` judges declarations and their members.
  ///
  /// - Parameters:
  ///   - declarations: `[Declaration]`. What to judge.
  ///   - surroundings: `Surroundings`. The file and the type that they stand in.
  ///   - project: `Project`. Everything that is checked.
  ///   - uses: `[String: [Use]]`. Every use of every name.
  ///   - conformances: `[String: Set<String>]`. The protocols of each type.
  /// - Returns: `[Finding]`. One for each declaration without use.
  private func unused(
    among declarations: [Declaration], surroundings: Surroundings, in project: Project,
    uses: [String: [Use]], conformances: [String: Set<String>]
  ) -> [Finding] {
    let file = project.files[surroundings.file]
    let protocols = conformances[plainName(surroundings.type?.name ?? "")] ?? []
    return declarations.flatMap { declaration -> [Finding] in
      let isPublic = isPublic(declaration, in: surroundings)
      let isStage = !Self.metalStages.isDisjoint(
        with: declaration.modifiers + declaration.attributes)
      let name = isStage ? Self.textMark + declaration.name : declaration.name
      let others = (uses[name] ?? []).filter {
        $0.file != surroundings.file || !declaration.extent.contains($0.place)
      }
      let isNeeded =
        others.contains { !$0.isTest || isPublic || file.isTest }
        || isCalledBySystem(declaration, in: surroundings.type, conformingTo: protocols)
        || (file.path == "Package.swift" && declaration.name == "package")
      let finding = Finding(
        path: file.path,
        position: declaration.position,
        message: """
          `\(declaration.name)` is \(others.isEmpty ? "not used" : "used only by tests"). Remove it.
          """
      )
      return (isNeeded ? [] : [finding])
        + unused(
          among: declaration.members,
          surroundings: Surroundings(
            file: surroundings.file, type: declaration, isPublic: isPublic),
          in: project, uses: uses, conformances: conformances
        )
    }
  }

  /// `isPublic(_:in:)` tells if other modules can use a declaration.
  ///
  /// - Parameters:
  ///   - declaration: `Declaration`. What to judge.
  ///   - surroundings: `Surroundings`. The type that it stands in.
  /// - Returns: `Bool`. Cases, and what a protocol requires, are as public as the type around them.
  private func isPublic(_ declaration: Declaration, in surroundings: Surroundings) -> Bool {
    let followsType =
      declaration.kind == .enumerationCase || surroundings.type?.kind == .protocol
    return (followsType && surroundings.isPublic)
      || !declaration.modifiers.filter(["open", "package", "public"].contains).isEmpty
  }

  /// `isCalledBySystem(_:in:conformingTo:)` tells if a declaration needs no visible use.
  ///
  /// - Parameters:
  ///   - declaration: `Declaration`. What to judge.
  ///   - type: `Declaration?`. The type or the extension that it stands in.
  ///   - protocols: `Set<String>`. The protocols and the superclass of that type.
  /// - Returns: `Bool`. `true` for what Apple's frameworks call, and for what has no name to find.
  private func isCalledBySystem(
    _ declaration: Declaration, in type: Declaration?, conformingTo protocols: Set<String>
  ) -> Bool {
    if declaration.modifiers.contains("override") { return true }
    switch declaration.kind {
    case .initializer, .deinitializer, .subscript, .extension:
      return true
    case .enumerationCase:
      return !protocols.isDisjoint(with: Self.listedTypes)
    case .function where !declaration.name.contains(/\w/):
      return true
    case .function where declaration.name == "main":
      return type?.attributes.contains("main") == true
    case .property where declaration.name == "unownedExecutor":
      return type?.kind == .actor
    default:
      return !Self.systemAttributes.isDisjoint(with: declaration.attributes)
        || protocols.contains { Self.requiredNames[$0]?.contains(declaration.name) == true }
    }
  }
}
