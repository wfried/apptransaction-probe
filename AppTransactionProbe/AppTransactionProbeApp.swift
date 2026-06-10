import StoreKit
import SwiftUI

@main
struct AppTransactionProbeApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @State private var output = "Click Run Probe to inspect StoreKit AppTransaction behavior."
    @State private var isRunning = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("AppTransaction Probe")
                .font(.largeTitle.bold())

            Button(isRunning ? "Running..." : "Run Probe") {
                runProbe()
            }
            .disabled(isRunning)

            ScrollView {
                Text(output)
                    .font(.system(.body, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding()
            }
            .border(.secondary)
            .frame(minHeight: 360)
        }
        .padding(28)
        .frame(minWidth: 900, minHeight: 560)
    }

    private func runProbe() {
        isRunning = true
        output = "Running..."

        Task {
            let lines = await ProbeRunner.run()
            await MainActor.run {
                output = lines.joined(separator: "\n")
                isRunning = false
            }
        }
    }
}

enum ProbeRunner {
    static func run() async -> [String] {
        var lines: [String] = []

        lines.append("Bundle ID: \(Bundle.main.bundleIdentifier ?? "<nil>")")
        lines.append("App version: \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "<nil>")")
        lines.append("Build: \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") ?? "<nil>")")
        lines.append("")

        if let deviceVerificationID = AppStore.deviceVerificationID {
            lines.append("deviceVerificationID available: true")
            lines.append("deviceVerificationID prefix: \(deviceVerificationID.uuidString.prefix(8))...")
        } else {
            lines.append("deviceVerificationID available: false")
        }

        lines.append("")

        do {
            let result = try await AppTransaction.shared
            lines.append("AppTransaction.shared returned")

            switch result {
            case .verified(let appTransaction):
                lines.append("verification: verified")
                lines.append("environment: \(appTransaction.environment)")
                lines.append("bundleID: \(appTransaction.bundleID)")
                lines.append("appID: \(String(describing: appTransaction.appID))")
                lines.append("originalAppVersion: \(appTransaction.originalAppVersion)")
                lines.append("appVersion: \(appTransaction.appVersion)")
                lines.append("signedDate: \(appTransaction.signedDate)")
                lines.append("jwsRepresentation length: \(result.jwsRepresentation.count)")
                appendJWSPayloadKeys(result.jwsRepresentation, to: &lines)

            case .unverified(let appTransaction, let verificationError):
                lines.append("verification: unverified")
                lines.append("environment: \(appTransaction.environment)")
                lines.append("bundleID: \(appTransaction.bundleID)")
                lines.append("appID: \(String(describing: appTransaction.appID))")
                lines.append("jwsRepresentation length: \(result.jwsRepresentation.count)")
                appendJWSPayloadKeys(result.jwsRepresentation, to: &lines)
                appendError(verificationError, label: "verification error", to: &lines)
            }
        } catch {
            lines.append("AppTransaction.shared threw")
            appendError(error, label: "error", to: &lines)
        }

        return lines
    }

    private static func appendError(_ error: Error, label: String, to lines: inout [String]) {
        lines.append("\(label) type: \(type(of: error))")
        lines.append("\(label) localizedDescription: \(error.localizedDescription)")

        if let storeKitError = error as? StoreKitError {
            appendStoreKitError(storeKitError, label: label, to: &lines)
        }

        let nsError = error as NSError
        lines.append("\(label) NSError domain: \(nsError.domain)")
        lines.append("\(label) NSError code: \(nsError.code)")
        if !nsError.userInfo.isEmpty {
            let keys = nsError.userInfo.keys.map(String.init(describing:)).sorted()
            lines.append("\(label) NSError userInfo keys: \(keys.joined(separator: ", "))")
        }
    }

    private static func appendStoreKitError(_ error: StoreKitError, label: String, to lines: inout [String]) {
        lines.append("\(label) StoreKitError: \(String(describing: error))")

        switch error {
        case .networkError(let urlError):
            lines.append("\(label) StoreKitError case: networkError")
            lines.append("\(label) URLError code: \(urlError.code)")
            lines.append("\(label) URLError rawValue: \(urlError.code.rawValue)")
            lines.append("\(label) URLError localizedDescription: \(urlError.localizedDescription)")
            if let failingURL = urlError.failureURLString {
                lines.append("\(label) URLError failingURLString: \(failingURL)")
            }
            let nsError = urlError as NSError
            if !nsError.userInfo.isEmpty {
                let keys = nsError.userInfo.keys.map(String.init(describing:)).sorted()
                lines.append("\(label) URLError userInfo keys: \(keys.joined(separator: ", "))")
            }
        case .systemError(let systemError):
            lines.append("\(label) StoreKitError case: systemError")
            appendError(systemError, label: "\(label) systemError", to: &lines)
        case .userCancelled:
            lines.append("\(label) StoreKitError case: userCancelled")
        case .notAvailableInStorefront:
            lines.append("\(label) StoreKitError case: notAvailableInStorefront")
        case .notEntitled:
            lines.append("\(label) StoreKitError case: notEntitled")
        case .unsupported:
            lines.append("\(label) StoreKitError case: unsupported")
        case .unknown:
            lines.append("\(label) StoreKitError case: unknown")
        @unknown default:
            lines.append("\(label) StoreKitError case: @unknown default")
        }
    }

    private static func appendJWSPayloadKeys(_ jwsRepresentation: String, to lines: inout [String]) {
        let parts = jwsRepresentation.split(separator: ".")
        guard parts.count >= 2 else {
            lines.append("jws payload: unavailable")
            return
        }

        guard
            let payloadData = base64URLDecode(String(parts[1])),
            let payloadObject = try? JSONSerialization.jsonObject(with: payloadData),
            let payload = payloadObject as? [String: Any]
        else {
            lines.append("jws payload: failed to decode")
            return
        }

        lines.append("jws payload keys: \(payload.keys.sorted().joined(separator: ", "))")
    }

    private static func base64URLDecode(_ value: String) -> Data? {
        var base64 = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let padding = (4 - base64.count % 4) % 4
        base64.append(String(repeating: "=", count: padding))
        return Data(base64Encoded: base64)
    }
}
