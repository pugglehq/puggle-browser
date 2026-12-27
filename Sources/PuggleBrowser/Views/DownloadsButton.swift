import SwiftUI

/// A button of the frame: the overall progress, and the list when it is clicked.
struct DownloadsButton: View {
    @Bindable var downloads: Downloads

    var body: some View {
        // Not there as long as nothing was downloaded.
        if !downloads.items.isEmpty { button }
    }

    private var button: some View {
        ChromeButton(title: "Downloads", icon: .download) {
            downloads.isListPresented.toggle()
        }
        .overlay {
            if downloads.hasActiveItems {
                Circle()
                    .trim(to: downloads.progress)
                    .stroke(Theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .allowsHitTesting(false)
            }
        }
        .popover(isPresented: $downloads.isListPresented, arrowEdge: .bottom) {
            DownloadsList(downloads: downloads)
        }
    }
}

private struct DownloadsList: View {
    let downloads: Downloads

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Downloads").font(.headline)
                Spacer()
                Button("Clear List", action: downloads.clearInactive)
                    .buttonStyle(.link)
                    .disabled(downloads.items.allSatisfy(\.isActive))
            }
            .padding(12)

            ScrollView {
                VStack(spacing: 4) {
                    ForEach(downloads.items) { DownloadRow(item: $0) }
                }
                .padding([.horizontal, .bottom], 12)
            }
            .frame(maxHeight: 320)
        }
        .frame(width: 340)
    }
}

private struct DownloadRow: View {
    let item: DownloadItem

    var body: some View {
        HStack(spacing: 10) {
            Icon(icon, size: 20)
                .foregroundStyle(Theme.ink2)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).lineLimit(1).truncationMode(.middle)
                if item.isActive, item.totalBytes != nil {
                    ProgressView(value: item.progress).controlSize(.small)
                }
                Text(status).font(.caption).foregroundStyle(Theme.ink2).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) { actions }
        }
        .padding(.vertical, 4)
        .help(item.name)
    }

    @ViewBuilder
    private var actions: some View {
        if item.isActive {
            ChromeButton(title: "Cancel", icon: .close, action: item.cancel)
        } else if item.state == .finished, let file = item.destination {
            ChromeButton(title: "Open", icon: .open) { NSWorkspace.shared.open(file) }
            ChromeButton(title: "Show in Finder", icon: .folder) {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            }
        } else if item.canRetry {
            ChromeButton(title: "Try Again", icon: .refresh, action: item.retry)
        }
    }

    private var icon: IconName {
        switch item.state {
        case .running: .download
        case .finished: .file
        case .cancelled: .close
        case .failed: .warn
        }
    }

    private var status: String {
        let received = item.receivedBytes.formatted(.byteCount(style: .file))
        switch item.state {
        case .running:
            guard let total = item.totalBytes else { return received }
            return "\(received) of \(total.formatted(.byteCount(style: .file)))"
        case .finished: return received
        case .cancelled: return "Cancelled"
        case .failed(let message): return message
        }
    }
}
