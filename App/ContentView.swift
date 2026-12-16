import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var tunnel = TunnelManager()
    @State private var checkResults: [CheckResult] = []
    @State private var isTesting = false
    @State private var showLog = false
    @State private var copiedAddress = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header
                statusCard
                toggleButton
                addressCard
                testCard
                if let error = tunnel.lastErrorMessage {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                logCard
                footnote
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text("Manfath")
                .font(.largeTitle.bold())
            Text(L10n.text("app.subtitle"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    private var statusCard: some View {
        VStack(spacing: 10) {
            Image(systemName: tunnel.isConnected ? "checkmark.shield.fill" : "shield.slash")
                .font(.system(size: 44))
                .foregroundStyle(tunnel.isConnected ? .green : .secondary)
            Text(tunnel.statusText)
                .font(.title2.bold())
            if tunnel.isConnected, let since = tunnel.connectedSince {
                TimelineView(.periodic(from: since, by: 1)) { context in
                    Text(L10n.format("connection.duration", durationText(from: since, to: context.date)))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    private var toggleButton: some View {
        Button {
            tunnel.toggle()
        } label: {
            HStack(spacing: 10) {
                if tunnel.isBusy {
                    ProgressView()
                        .tint(.white)
                }
                Text(L10n.text(tunnel.isConnected || tunnel.isBusy ? "button.stopTunnel" : "button.startTunnel"))
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        }
        .buttonStyle(.borderedProminent)
        .tint(tunnel.isConnected || tunnel.isBusy ? .red : .teal)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var addressCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.text("address.title"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(TunnelManager.deviceAddress)
                    .font(.title3.bold())
                    .monospacedDigit()
                    .environment(\.layoutDirection, .leftToRight)
            }
            Spacer()
            Button {
                UIPasteboard.general.string = TunnelManager.deviceAddress
                copiedAddress = true
                tunnel.appendLog(L10n.format("log.addressCopied", TunnelManager.deviceAddress))
            } label: {
                Label(L10n.text(copiedAddress ? "button.copied" : "button.copy"),
                      systemImage: copiedAddress ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(.bordered)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var testCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.text("test.title"))
                    .font(.headline)
                Spacer()
                Button {
                    runTest()
                } label: {
                    if isTesting {
                        ProgressView()
                    } else {
                        Text(L10n.text("button.testNow"))
                    }
                }
                .buttonStyle(.bordered)
                .disabled(isTesting)
            }
            if checkResults.isEmpty {
                Text(L10n.text("test.description"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(checkResults) { result in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: result.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(result.passed ? .green : .red)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(result.title)
                                .font(.subheadline.bold())
                            Text(result.detail)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var logCard: some View {
        DisclosureGroup(isExpanded: $showLog) {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(tunnel.logLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.caption.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.top, 8)
            }
            .frame(maxHeight: 220)
        } label: {
            Text(L10n.text("log.title"))
                .font(.headline)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var footnote: some View {
        Text(L10n.text("footnote.local"))
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func runTest() {
        isTesting = true
        ReachabilityTester.run { results in
            checkResults = results
            isTesting = false
            let summary = results.map { "\($0.title): \(L10n.text($0.passed ? "test.passed" : "test.failed"))" }
                .joined(separator: ", ")
            tunnel.appendLog(L10n.format("log.testSummary", summary))
        }
    }

    private func durationText(from start: Date, to end: Date) -> String {
        let total = max(0, Int(end.timeIntervalSince(start)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
