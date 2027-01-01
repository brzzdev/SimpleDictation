import Foundation
import FoundationModels
import NaturalLanguage

struct Case: Codable { let id, set, transcript, expected: String }

struct Row: Codable {
  var config: String
  var id: String
  var run: Int
  var output: String
  var seconds: Double
  var lastSentenceSeconds: Double?
  var markersKept = true
  var inputTokens: Int?
  var outputTokens: Int?
  var error: String?
  var load = currentLoad()
}

func currentLoad() -> Double {
  var load = 0.0
  getloadavg(&load, 1)
  return load
}

struct Reply { var text: String; var inputTokens: Int?; var outputTokens: Int? }
struct Failure: Error, CustomStringConvertible { let description: String }

func option(_ name: String) -> String? {
  guard let index = CommandLine.arguments.firstIndex(of: "--\(name)") else { return nil }
  let next = index + 1
  return next < CommandLine.arguments.count && !CommandLine.arguments[next].hasPrefix("--") ? CommandLine.arguments[next] : ""
}

func emit(_ row: Row) throws {
  let encoder = JSONEncoder()
  encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
  print(String(decoding: try encoder.encode(row), as: UTF8.self))
  fflush(stdout)
}

func sentences(_ text: String) -> [(text: String, gap: String)] {
  let tokenizer = NLTokenizer(unit: .sentence)
  var pieces: [(String, String)] = []
  for line in text.matches(of: /([^\n]+)(\n*)/) {
    let content = String(line.1)
    tokenizer.string = content
    let ranges = tokenizer.tokens(for: content.startIndex..<content.endIndex)
    for (index, range) in ranges.enumerated() {
      let piece = content[range]
      let trimmed = piece.trimmingCharacters(in: .whitespaces)
      pieces.append((trimmed, index == ranges.count - 1 ? String(line.2) : " "))
    }
  }
  return pieces
}

func limited(_ seconds: Double, _ body: @escaping @Sendable () async throws -> Reply) async throws -> Reply {
  try await withThrowingTaskGroup(of: Reply.self) { group in
    group.addTask(operation: body)
    group.addTask {
      try await Task.sleep(for: .seconds(seconds))
      throw Failure(description: "time limit")
    }
    defer { group.cancelAll() }
    return try await group.next()!
  }
}

let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)

func askApple(_ text: String, prompt: String) async throws -> Reply {
  let cap = try await model.tokenCount(for: Prompt(text)) * 2 + 50
  let session = LanguageModelSession(model: model, instructions: prompt)
  let response = try await session.respond(
    to: message.replacing("{text}", with: text),
    options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: cap))
  let output = response.usage.output.totalTokenCount
  if output >= cap { throw Failure(description: "reached the response cap") }
  return Reply(text: response.content, inputTokens: response.usage.input.totalTokenCount, outputTokens: output)
}

func askOpenAI(_ text: String, prompt: String, model: String, tier: String, key: String) async throws -> Reply {
  let cap = max(text.utf8.count / 4 * 2 + 50, 100)
  var request = URLRequest(url: URL(string: "https://api.openai.com/v1/responses")!)
  request.httpMethod = "POST"
  request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
  request.setValue("application/json", forHTTPHeaderField: "Content-Type")
  request.httpBody = try JSONSerialization.data(withJSONObject: [
    "model": model, "instructions": prompt, "input": message.replacing("{text}", with: text),
    "reasoning": ["effort": "none"], "store": false, "service_tier": tier, "max_output_tokens": cap,
    "text": ["format": [
      "type": "json_schema", "name": "cleaned", "strict": true,
      "schema": ["type": "object", "properties": ["text": ["type": "string"]], "required": ["text"], "additionalProperties": false],
    ]],
  ])
  let (data, response) = try await web.data(for: request)
  let status = (response as! HTTPURLResponse).statusCode
  guard status == 200, let body = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
    throw Failure(description: "HTTP \(status): \(String(decoding: data.prefix(300), as: UTF8.self))")
  }
  guard body["status"] as? String == "completed" else { throw Failure(description: "status \(body["status"] ?? "?")") }
  let content = (body["output"] as? [[String: Any]] ?? []).flatMap { $0["content"] as? [[String: Any]] ?? [] }
  guard let json = content.first(where: { $0["type"] as? String == "output_text" })?["text"] as? String,
    let object = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: String], let text = object["text"]
  else { throw Failure(description: "refused") }
  let usage = body["usage"] as? [String: Any]
  return Reply(text: text, inputTokens: usage?["input_tokens"] as? Int, outputTokens: usage?["output_tokens"] as? Int)
}

/// Quality only: Codex adds its own text to the request, and its timing isn't the API's.
func askCodex(_ text: String, model: String, home: String) throws -> Reply {
  let process = Process(), input = Pipe(), output = Pipe()
  process.executableURL = URL(filePath: "/usr/bin/env")
  process.arguments = [
    "codex", "exec", "--model", model, "--effort", "none", "--ephemeral", "--ignore-rules", "--sandbox", "read-only",
    "--web-search", "disabled", "--skip-git-repo-check", "--cd", home + "/../empty", "--output-schema", home + "/../schema.json", "--json", "-",
  ]
  process.environment = ProcessInfo.processInfo.environment.merging(["CODEX_HOME": home]) { $1 }
  process.standardInput = input
  process.standardOutput = output
  process.standardError = FileHandle.nullDevice
  try process.run()
  input.fileHandleForWriting.write(Data(message.replacing("{text}", with: text).utf8))
  try input.fileHandleForWriting.close()
  let lines = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).split(separator: "\n")
  process.waitUntilExit()
  var reply: String?, usage: [String: Any] = [:], problem = ""
  for line in lines {
    guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
    if let item = event["item"] as? [String: Any], item["type"] as? String == "agent_message" { reply = item["text"] as? String }
    if let total = event["usage"] as? [String: Any] { usage = total }
    if let type = event["type"] as? String, type.contains("error") || type.contains("failed") { problem = String(line.prefix(300)) }
  }
  guard let reply, let object = try? JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: String], let cleaned = object["text"]
  else { throw Failure(description: "no text: \(reply ?? problem)") }
  if let reasoning = usage["reasoning_output_tokens"] as? Int, reasoning > 0 { throw Failure(description: "reasoned for \(reasoning) tokens") }
  return Reply(text: cleaned, inputTokens: usage["input_tokens"] as? Int, outputTokens: usage["output_tokens"] as? Int)
}

let here = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let wanted = option("set").map { Set($0.split(separator: ",").map(String.init)) }
let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: here.appending(path: "cases.json")))
  .filter { wanted?.contains($0.set) ?? true }
let rules = try Rules(
  spellingsURL: here.appending(path: "spellings.tsv"),
  vocabulary: ["/tackle", "DeepL", "foregroundColor", "Handy", "Tuist"])
let runs = option("runs").flatMap(Int.init) ?? 1
let mode = CommandLine.arguments.dropFirst().first ?? "rules"
let clock = ContinuousClock()
let web = URLSession(configuration: .ephemeral)

func seconds(_ start: ContinuousClock.Instant) -> Double { (clock.now - start) / .seconds(1) }

if mode == "rules" {
  let steps = option("without-formats") == nil ? Rules.Step.allCases : Rules.Step.allCases.filter { $0 != .formats }
  for item in cases {
    for run in 1...runs {
      let start = clock.now
      let output = rules.apply(item.transcript, steps: steps)
      try emit(Row(config: option("config") ?? "rules", id: item.id, run: run, output: output, seconds: seconds(start)))
    }
  }
  exit(0)
}

let promptParts = try String(contentsOf: here.appending(path: option("prompt") ?? "prompt.txt"), encoding: .utf8)
  .components(separatedBy: "=====").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
let prompt = promptParts[0]
let message = promptParts.count > 1 ? promptParts[1] : "<transcript>{text}</transcript>"
let key = mode == "openai" ? try String(contentsOfFile: option("key-file")!, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines) : ""
let openAIModel = option("model") ?? "gpt-6-luna", tier = option("tier") ?? "default"
if mode == "openai" {
  var request = URLRequest(url: URL(string: "https://api.openai.com/v1/models/\(openAIModel)")!)
  request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
  _ = try await web.data(for: request)
}

@Sendable func ask(_ text: String) async throws -> Reply {
  try await limited(option("limit").flatMap(Double.init) ?? 5) {
    switch mode {
    case "codex": try askCodex(text, model: openAIModel, home: option("home")!)
    case "openai": try await askOpenAI(text, prompt: prompt, model: openAIModel, tier: tier, key: key)
    default: try await askApple(text, prompt: prompt)
    }
  }
}

for item in cases {
  for run in 1...runs {
    if mode == "apple" {
      LanguageModelSession(model: model, instructions: prompt).prewarm()
      try await Task.sleep(for: .seconds(0.5))
    }
    var row = Row(config: option("config") ?? mode, id: item.id, run: run, output: "", seconds: 0)
    let start = clock.now
    let prepared = option("no-rules") == nil ? rules.apply(item.transcript) : item.transcript
    let (marked, names) = option("no-rules") == nil ? rules.mark(prepared) : (prepared, [])
    do {
      var output = ""
      if option("by-sentence") != nil {
        for piece in sentences(marked) {
          let bullet = piece.text.hasPrefix("- ") ? "- " : ""
          let sentenceStart = clock.now
          let reply = try await ask(String(piece.text.dropFirst(bullet.count)))
          row.lastSentenceSeconds = seconds(sentenceStart)
          row.inputTokens = (row.inputTokens ?? 0) + (reply.inputTokens ?? 0)
          row.outputTokens = (row.outputTokens ?? 0) + (reply.outputTokens ?? 0)
          output += bullet + reply.text.trimmingCharacters(in: .whitespacesAndNewlines) + piece.gap
        }
      } else {
        let reply = try await ask(marked)
        output = reply.text
        row.inputTokens = reply.inputTokens
        row.outputTokens = reply.outputTokens
      }
      (row.output, row.markersKept) = rules.unmark(output.trimmingCharacters(in: .whitespacesAndNewlines), names: names)
    } catch {
      row.error = "\(error)"
    }
    row.seconds = seconds(start)
    try emit(row)
  }
}
