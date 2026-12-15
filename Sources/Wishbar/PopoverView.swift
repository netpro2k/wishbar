import Charts
import SwiftUI

/// The panel that drops down from the menu bar item.
struct PopoverView: View {
    let model: AppModel
    var openSettings: () -> Void
    var quit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if let appID = model.prefs.appID, model.isConfigured {
                stats
                chart
                milestone
                if let error = model.lastError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Divider()
                links(appID: appID)
            } else {
                setupCard
            }
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 320)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "heart.fill")
                .foregroundStyle(Theme.accent)
            Text(model.appName ?? "Wishbar")
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
            if model.isConfigured {
                Button(action: { model.refresh() }) {
                    Image(systemName: "arrow.clockwise")
                        .rotationEffect(.degrees(model.refreshing ? 360 : 0))
                        .animation(model.refreshing ? .linear(duration: 1).repeatForever(autoreverses: false) : .default,
                                   value: model.refreshing)
                }
                .buttonStyle(.borderless)
                .help("Refresh now")
                .disabled(model.refreshing)
            }
        }
    }

    private var stats: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(model.displayed.map(Format.number) ?? "—")
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .contentTransition(.numericText(value: Double(model.displayed ?? 0)))
                    .animation(.snappy, value: model.displayed)
                Text("wishlists")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            if let progress = model.progress {
                Text(progress).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                StatPill(title: "Today", value: model.net(lastDays: 1))
                    .help("Steam days are in UTC")
                StatPill(title: "7 days", value: model.net(lastDays: 7))
                StatPill(title: "30 days", value: model.net(lastDays: 30))
            }
        }
    }

    private var chart: some View {
        let points = model.history(days: 14)
        return VStack(alignment: .leading, spacing: 6) {
            Text("Last 14 days")
                .font(.caption)
                .foregroundStyle(.secondary)
            Chart(points) { p in
                BarMark(
                    x: .value("Day", p.date, unit: .day),
                    y: .value("Net wishlists", p.net)
                )
                .foregroundStyle(p.net >= 0 ? AnyShapeStyle(Theme.barGradient) : AnyShapeStyle(.secondary))
                .cornerRadius(2)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day(), centered: false)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3))
            }
            .frame(height: 84)
        }
    }

    @ViewBuilder private var milestone: some View {
        let rule = model.prefs.milestoneRule
        if let total = model.displayed, let next = Milestone.next(after: total, rule: rule) {
            let prev = Milestone.highest(atOrBelow: total, rule: rule)
            let fraction = Double(total - prev) / Double(max(next.value - prev, 1))
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Next milestone")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(next.isMajor ? "🏆 \(Format.number(next.value))" : "🎉 \(Format.number(next.value))")
                        .fontWeight(.semibold)
                }
                .font(.callout)
                MilestoneBar(fraction: fraction)
                Text("\(Format.number(next.value - total)) to go")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func links(appID: Int) -> some View {
        HStack(spacing: 8) {
            Button {
                NSWorkspace.shared.open(Links.wishlistReport(appID))
            } label: {
                Label("Wishlist Report", systemImage: "chart.bar.xaxis")
                    .frame(maxWidth: .infinity)
            }
            Button {
                Links.openInSteam(appID)
            } label: {
                Label("Store Page", systemImage: "cart")
                    .frame(maxWidth: .infinity)
            }
        }
        .controlSize(.large)
    }

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Track your Steam wishlists")
                .font(.title3.weight(.semibold))
            Text("Add your game's App ID and a Steamworks Financial API key to get started.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Set Up Wishbar…", action: openSettings)
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
                .controlSize(.large)
        }
    }

    private var footer: some View {
        HStack {
            Group {
                if let updated = model.lastUpdated {
                    Text("Checked \(updated, format: .relative(presentation: .named))")
                } else if model.refreshing {
                    Text("Checking…")
                } else {
                    Text("Every \(model.prefs.pollMinutes) minutes")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            Spacer()
            Button(action: openSettings) { Image(systemName: "gearshape") }
                .buttonStyle(.borderless)
                .help("Settings…")
                .keyboardShortcut(",")
            Button(action: quit) { Image(systemName: "power") }
                .buttonStyle(.borderless)
                .help("Quit Wishbar")
                .keyboardShortcut("q")
        }
    }
}

private struct MilestoneBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(Theme.barGradientHorizontal)
                    .frame(width: max(8, geo.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 8)
        .animation(.snappy, value: fraction)
    }
}

private struct StatPill: View {
    let title: String
    let value: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value > 0 ? "+\(Format.number(value))" : Format.number(value))
                .font(.system(.body, design: .rounded).weight(.semibold))
                .foregroundStyle(value > 0 ? Color.green : .primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
