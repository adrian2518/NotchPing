import Foundation
import NotchPingCore

let usage = """
    usage: notch [-a app] [-b bundle.id] [-i sf.symbol] [-d seconds] <title> [body]
           notch --status

      -a   app or source name (e.g. Telegram)
      -b   bundle id of the app (e.g. com.microsoft.teams2): enables rules and the real icon
      -i   SF Symbol for the icon (e.g. paperplane.fill)
      -d   seconds the popup stays open
      --status   print NotchPing's diagnostics (JSON)

    example:
      notch -a Telegram "Marta" "Lunch?"
    """

func fail(_ message: String, code: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data("notch: \(message)\n".utf8))
    exit(code)
}

var args = Array(CommandLine.arguments.dropFirst())
var app: String?, icon: String?, bundleId: String?, duration: Double?
var positional: [String] = []
var wantsStatus = false

while !args.isEmpty {
    let a = args.removeFirst()
    switch a {
    case "-a": app = args.isEmpty ? nil : args.removeFirst()
    case "-b": bundleId = args.isEmpty ? nil : args.removeFirst()
    case "-i": icon = args.isEmpty ? nil : args.removeFirst()
    case "-d": duration = args.isEmpty ? nil : Double(args.removeFirst())
    case "--status": wantsStatus = true
    case "-h", "--help":
        print(usage)
        exit(0)
    default: positional.append(a)
    }
}

guard let token = AuthToken.read() else {
    fail("no token found. Open NotchPing.app once: it creates \(AuthToken.defaultURL.path)")
}

var request: URLRequest
if wantsStatus {
    request = URLRequest(url: URL(string: "http://127.0.0.1:\(NotchPingConfig.port)/status")!)
} else {
    guard let title = positional.first, !title.isEmpty else { fail(usage, code: 2) }
    let body = positional.count > 1 ? positional.dropFirst().joined(separator: " ") : nil
    let payload = NotificationPayload(title: title, body: body, app: app, icon: icon, duration: duration, bundleId: bundleId)
    request = URLRequest(url: URL(string: "http://127.0.0.1:\(NotchPingConfig.port)/notify")!)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONEncoder().encode(payload)
}
request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
request.timeoutInterval = 3

let semaphore = DispatchSemaphore(value: 0)
nonisolated(unsafe) var outcome: Result<Data, Error> = .success(Data())
URLSession.shared.dataTask(with: request) { data, response, error in
    if error != nil {
        outcome = .failure(URLError(.cannotConnectToHost))
    } else if let http = response as? HTTPURLResponse, http.statusCode != 200 {
        outcome = .failure(NSError(domain: "notch", code: http.statusCode))
    } else {
        outcome = .success(data ?? Data())
    }
    semaphore.signal()
}.resume()
semaphore.wait()

switch outcome {
case .success(let data):
    if wantsStatus { FileHandle.standardOutput.write(data + Data("\n".utf8)) }
case .failure(let error as URLError) where error.code == .cannotConnectToHost:
    fail("cannot connect to NotchPing (is it running?)")
case .failure(let error):
    fail("server answered \((error as NSError).code)")
}
