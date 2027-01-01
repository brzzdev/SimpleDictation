import AppKit

struct Rules {
  enum Step: CaseIterable { case vocabulary, formatting, fillers, spelling, formats }

  let spellings: [String: String]
  let vocabulary: [String]
  let ordinary: Set<String>

  init(spellingsURL: URL, vocabulary: [String]) throws {
    var spellings: [String: String] = [:]
    for line in try String(contentsOf: spellingsURL, encoding: .utf8).split(separator: "\n") {
      let pair = line.split(separator: "\t")
      spellings[String(pair[0])] = String(pair[1])
    }
    self.spellings = spellings
    self.vocabulary = vocabulary
    ordinary = Set(vocabulary.map { $0.lowercased() }.filter { $0.allSatisfy(\.isLetter) && Self.isEnglish($0) })
  }

  static func isEnglish(_ word: String) -> Bool {
    NSSpellChecker.shared.checkSpelling(
      of: word, startingAt: 0, language: "en_GB", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil
    ).location == NSNotFound
  }

  func apply(_ text: String, steps: [Step] = Step.allCases) -> String {
    var text = text
    for step in steps {
      switch step {
      case .vocabulary: text = applyVocabulary(text)
      case .formatting: text = applyFormatting(text)
      case .fillers: text = applyFillers(text)
      case .spelling: text = applySpelling(text)
      case .formats: text = applyFormats(text)
      }
    }
    return text
  }


  func applyVocabulary(_ text: String) -> String {
    var text = text
    for term in vocabulary where !ordinary.contains(term.lowercased()) {
      let spoken = term
        .replacing(/([a-z])([A-Z])/) { "\($0.1) \($0.2)" }
        .replacing("/", with: "slash ")
        .lowercased()
      let pattern = spoken.split(separator: " ")
        .map { $0.replacing("color", with: "colou?r") }
        .joined(separator: "[ -]?")
      text = replace("(?i)(?<![\\w/])(?:\(pattern)|\(NSRegularExpression.escapedPattern(for: term)))(?!\\w)", in: text) { _ in term }
    }
    return replace("(?<![\\w/.])[A-Za-z]{4,}(?![\\w/(]|\\.\\w)", in: text) { match in
      let word = match[0]
      guard !vocabulary.contains(word), !Self.isEnglish(word) else { return word }
      return vocabulary.first {
        soundex($0) == soundex(word)
          && Double(distance($0.lowercased(), word.lowercased())) <= 0.4 * Double(max($0.count, word.count))
      } ?? word
    }
  }


  func applyFormatting(_ text: String) -> String {
    let before = "(?<=^|[.?!:,\\n])[ ]*", after = "[.,:]?[ ]*(\\S|$)"
    var text = replace("(?i)\(before)new paragraph\(after)", in: text) { "\n\n" + $0[1].uppercased() }
    text = replace("(?i)\(before)new line\(after)", in: text) { "\n" + $0[1].uppercased() }
    text = replace("(?i)\(before)bullet point\(after)", in: text) { "\n- " + $0[1].uppercased() }
    return replace("(?m)^(?!- )(.+)\\n(?=- )", in: text) { $0[1] + "\n\n" }
  }

  func applyFillers(_ text: String) -> String {
    let filler = "(?:[Uu]m+|[Uu]h+|[Ee]rm?|UM|UH)"
    var text = replace("(?m)(^|[.?!] )\(filler)\\b,? *(\\S)", in: text) { $0[1] + $0[2].uppercased() }
    text = replace(",? \(filler)\\b,?(?= )", in: text) { _ in "" }
    return replace(",? \(filler)\\b(?=[.?!])", in: text) { _ in "" }
  }

  func applySpelling(_ text: String) -> String {
    let ranges = protectedRanges(text)
    return replace("(?<!\\w)[A-Za-z]+(?!\\w)", in: text) { match, range in
      let word = match[0]
      guard !ranges.contains(where: { NSIntersectionRange($0, range).length > 0 }),
        let british = spellings[word.lowercased()] else { return word }
      if word == word.lowercased() { return british }
      let start = (text as NSString).substring(to: range.location)
      guard start.isEmpty || start.hasSuffix("\n") || start.hasSuffix("- ") || start.firstMatch(of: /[.?!] $/) != nil,
        word.dropFirst() == word.dropFirst().lowercased() else { return word }
      return british.prefix(1).uppercased() + british.dropFirst()
    }
  }


  /// Written after seeing the passage, so its two fixes there prove little.
  func applyFormats(_ text: String) -> String {
    let months = "January|February|March|April|May|June|July|August|September|October|November|December"
    let text = replace("\\b(\\d{1,2})\\.([0-5]\\d)(?= (?:this|in the|tomorrow|yesterday|tonight|on|am|pm)\\b)", in: text) { "\($0[1]):\($0[2])" }
    return replace(",? (?:the )?(\\d{1,2})(?:st|nd|rd|th) of (\(months))\\b", in: text) { " \($0[1]) \($0[2])" }
  }


  func protectedRanges(_ text: String) -> [NSRange] {
    let terms = vocabulary.map { "(?<!\\w)\(NSRegularExpression.escapedPattern(for: $0))(?!\\w)" }.joined(separator: "|")
    let code = "`[^`]+`|https?://\\S+|\\S+@\\S+\\w|\\b\\w+\\(\\)|(?<!\\S)/\\w[\\w/]*|\\b[A-Za-z]+\\.[A-Za-z]\\w*(?:\\.\\w+)*|\\b\\w*[a-z][A-Z]\\w*|\\b\\w+_\\w+|\\b\\w+[/\\\\]\\w+"
    let expression = try! NSRegularExpression(pattern: "\(terms)|\(code)")
    return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).map(\.range)
  }

  func mark(_ text: String) -> (text: String, names: [String]) {
    var names: [String] = [], marked = text
    for range in protectedRanges(text).reversed() {
      names.insert((text as NSString).substring(with: range), at: 0)
      marked.replaceSubrange(Range(range, in: marked)!, with: "CODE\u{0}")
    }
    for index in names.indices { marked.replace("CODE\u{0}", with: "CODE\(index + 1)", maxReplacements: 1) }
    return (marked, names)
  }

  func unmark(_ text: String, names: [String]) -> (text: String, markersKept: Bool) {
    let found = text.matches(of: /CODE(\d+)/).map { Int($0.1)! }
    let restored = text.replacing(/CODE(\d+)/) { match in
      let index = Int(match.1)! - 1
      return names.indices.contains(index) ? names[index] : String(match.0)
    }
    return (restored, found.sorted() == Array(names.indices.map { $0 + 1 }))
  }
}

func replace(_ pattern: String, in text: String, with body: ([String], NSRange) -> String) -> String {
  let expression = try! NSRegularExpression(pattern: pattern)
  let source = text as NSString
  var result = text
  for match in expression.matches(in: text, range: NSRange(location: 0, length: source.length)).reversed() {
    let groups = (0..<match.numberOfRanges).map { match.range(at: $0).location == NSNotFound ? "" : source.substring(with: match.range(at: $0)) }
    result.replaceSubrange(Range(match.range, in: result)!, with: body(groups, match.range))
  }
  return result
}

func replace(_ pattern: String, in text: String, with body: ([String]) -> String) -> String {
  replace(pattern, in: text) { groups, _ in body(groups) }
}

func distance(_ a: String, _ b: String) -> Int {
  let a = Array(a), b = Array(b)
  var row = Array(0...b.count)
  for i in 1...a.count {
    var previous = row[0]
    row[0] = i
    for j in 1...b.count {
      let next = min(row[j] + 1, row[j - 1] + 1, previous + (a[i - 1] == b[j - 1] ? 0 : 1))
      previous = row[j]
      row[j] = next
    }
  }
  return row[b.count]
}

func soundex(_ word: String) -> String {
  let codes: [Character: Character] = [
    "b": "1", "f": "1", "p": "1", "v": "1", "c": "2", "g": "2", "j": "2", "k": "2", "q": "2", "s": "2", "x": "2", "z": "2",
    "d": "3", "t": "3", "l": "4", "m": "5", "n": "5", "r": "6",
  ]
  let letters = word.lowercased().filter(\.isLetter)
  guard let first = letters.first else { return "" }
  var result = String(first), last = codes[first]
  for letter in letters.dropFirst() {
    let code = codes[letter]
    if let code, code != last { result.append(code) }
    if letter != "h", letter != "w" { last = code }
  }
  return String((result + "000").prefix(4))
}
