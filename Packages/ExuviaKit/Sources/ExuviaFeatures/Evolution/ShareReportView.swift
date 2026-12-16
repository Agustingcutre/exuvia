import SwiftUI
import ExuviaCore
import ExuviaDesign

/// Period covered by a shareable report.
public enum ReportPeriod: String, CaseIterable, Identifiable {
    case week, month
    public var id: String { rawValue }
}

/// Everything a share card shows, computed once so the preview and the
/// exported image are identical. Contains no screen-time data from the
/// system and nothing identifying: only minutes the user invested.
public struct ReportSnapshot: Equatable {
    public var period: ReportPeriod
    public var window: DateInterval
    public var totalMinutes: Int
    public var offlineMinutes: Int
    public var activityMinutes: Int
    public var activeDays: Int
    public var stage: EvolutionStage
    public var evolution: EvolutionState
}

extension AppModel {
    func reportSnapshot(_ period: ReportPeriod) -> ReportSnapshot {
        let window = period == .week ? TimeBank.week(containing: now, calendar: calendar) : TimeBank.month(containing: now, calendar: calendar)
        let bank = timeBank(window)
        let evo = evolution
        return ReportSnapshot(period: period, window: window, totalMinutes: bank.totalMinutes, offlineMinutes: Int(bank.offlineSeconds / 60), activityMinutes: Int(bank.activitySeconds / 60), activeDays: bank.activeDays, stage: evo.stage, evolution: evo)
    }
}

/// Share sheet. Nothing is ever shared automatically: the user sees the exact
/// image, then chooses where (or whether) it goes.
struct ShareReportView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var period: ReportPeriod = .week
    @State private var image: Image?

    var body: some View {
        let snapshot = model.reportSnapshot(period)
        NavigationStack {
            ExScrollView {
                VStack(spacing: Space.l) {
                    ExSegmented(selection: $period, options: [(ReportPeriod.week, L("report.week")), (ReportPeriod.month, L("report.month"))])

                    ReportCard(snapshot: snapshot, staticOrganism: false)
                        .frame(width: 320, height: 568)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
                        .shadow(color: .black.opacity(0.3), radius: 24, y: 10)
                        .accessibilityElement(children: .combine)

                    Text(L("report.privacy")).textStyle(.caption).foregroundStyle(Palette.inkTertiary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)

                    if let image {
                        ShareLink(item: image, preview: SharePreview(L("report.share.title"), image: image)) {
                            Label(L("report.share"), systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.exPrimary)
                        .simultaneousGesture(TapGesture().onEnded { model.track(.reportShared) })
                    }
                }
                .padding(Space.margin)
            }
            .exScreenBackground()
            .navigationTitle(L("report.title"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("common.close")) { dismiss() } } }
        }
        .task(id: period) { render(snapshot) }
    }

    @MainActor private func render(_ snapshot: ReportSnapshot) {
        let renderer = ImageRenderer(content: ReportCard(snapshot: snapshot, staticOrganism: true).frame(width: 360, height: 640).environment(\.colorScheme, .dark))
        renderer.scale = 3
        guard let cg = renderer.cgImage else { image = nil; return }
        image = Image(decorative: cg, scale: 1)
    }
}

/// The share template: 9:16, obsidian, a single bright number, the organism.
public struct ReportCard: View {
    let snapshot: ReportSnapshot
    let staticOrganism: Bool

    public init(snapshot: ReportSnapshot, staticOrganism: Bool) {
        self.snapshot = snapshot
        self.staticOrganism = staticOrganism
    }

    public var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    ExuviaMark(lineColor: Palette.bone, seedColor: Palette.growth).frame(width: 22, height: 22)
                    Text("EXUVIA").font(.system(size: 11, weight: .regular)).tracking(5).foregroundStyle(Palette.bone)
                    Spacer()
                    Text(periodText).font(.system(size: 10, weight: .semibold)).tracking(1.4).textCase(.uppercase).foregroundStyle(Palette.ash)
                }
                Spacer()
                Text(L("report.card.eyebrow")).font(.system(size: 11, weight: .semibold)).tracking(1.6).textCase(.uppercase).foregroundStyle(Palette.growth)
                    .padding(.bottom, 6)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(snapshot.totalMinutes >= 60 ? Format.hours(snapshot.totalMinutes) : "\(snapshot.totalMinutes)")
                        .font(.system(size: 76, weight: .thin)).monospacedDigit()
                        .foregroundStyle(Palette.bone)
                        .minimumScaleFactor(0.6).lineLimit(1)
                    Text(snapshot.totalMinutes >= 60 ? L("unit.hours.short") : L("unit.minutes.short"))
                        .font(.system(size: 22, weight: .light)).foregroundStyle(Palette.ash)
                }
                Text(L("report.card.subtitle")).font(.system(size: 17, weight: .regular, design: .serif)).italic().foregroundStyle(Palette.bone.opacity(0.85))
                    .padding(.bottom, 26)
                HStack(alignment: .top, spacing: 22) {
                    stat(Format.duration(minutes: snapshot.offlineMinutes), L("bucket.offline"))
                    stat(Format.duration(minutes: snapshot.activityMinutes), L("report.card.practice"))
                    stat("\(snapshot.activeDays)", L("report.card.days"))
                }
                .padding(.bottom, 26)
                Rectangle().fill(Palette.bone.opacity(0.15)).frame(height: 1).padding(.bottom, 12)
                HStack {
                    Text(snapshot.stage.title).font(.system(size: 12, weight: .semibold)).tracking(1.2).textCase(.uppercase).foregroundStyle(Palette.bone)
                    Spacer()
                    Text(L("brand.tagline")).font(.system(size: 11, weight: .regular)).foregroundStyle(Palette.ash)
                }
            }
            .padding(28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            // The organism bleeds off the edge without widening the card.
            Rectangle().fill(Palette.obsidian)
                .overlay {
                    EvolutionOrganism(OrganismParameters(snapshot.evolution), animated: !staticOrganism, fixedTime: staticOrganism ? 4 : nil)
                        .frame(width: 420, height: 420)
                        .opacity(0.9)
                        .offset(x: 90, y: 40)
                }
                .clipped()
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.system(size: 19, weight: .light)).monospacedDigit().foregroundStyle(Palette.bone)
            Text(label).font(.system(size: 10, weight: .semibold)).tracking(1).textCase(.uppercase).foregroundStyle(Palette.ash)
        }
    }

    private var periodText: String {
        let f = DateFormatter()
        f.locale = L10n.locale
        if snapshot.period == .month {
            f.setLocalizedDateFormatFromTemplate("MMMM yyyy")
            return f.string(from: snapshot.window.start)
        }
        f.setLocalizedDateFormatFromTemplate("d MMM")
        let end = snapshot.window.end.addingTimeInterval(-1)
        return "\(f.string(from: snapshot.window.start)) – \(f.string(from: end))"
    }
}
