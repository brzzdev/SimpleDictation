import Foundation
let home = String(cString: getpwuid(getuid())!.pointee.pw_dir)
print("container home:", NSHomeDirectory() != home)
for path in ["\(home)/.local/bin/codex", "\(home)/.codex-personal/auth.json"] {
  print(path.replacingOccurrences(of: home, with: "~"), "readable:", FileManager.default.isReadableFile(atPath: path))
}
let process = Process()
process.executableURL = URL(filePath: "\(home)/.local/bin/codex")
process.arguments = ["--version"]
do { try process.run(); process.waitUntilExit(); print("codex exit", process.terminationStatus, process.terminationReason.rawValue) } catch { print("run failed:", error.localizedDescription) }
