import SwiftUI
import Charts
import ExuviaCore
import ExuviaDesign

struct EvolutionView: View {
    @State private var contemplating = false
    @State private var showsShare = false
    @State private var editingRitual: Ritual?
    @State private var newRitual = false

    var body: some View {
        ExScrollView {
            EvolutionContent(contemplating: $contemplating, showsShare: $showsShare, editingRitual: $editingRitual, newRitual: $newRitual)
                .padding(.bottom, Space.xxl)
        }
        .exScreenBackground()
        .exHideNavigationBar()
        .navigationDestination(for: TransformationProgram.self) { ProgramDetailView(program: $0) }
        .exFullScreenCover(isPresented: $contemplating) { ContemplationView() }
        .sheet(isPresented: $showsShare) { ShareReportView() }
        .sheet(item: $editingRitual) { ritual in NavigationStack { RitualEditor(ritual: ritual) } }
        .sheet(isPresented: $newRitual) { NavigationStack { RitualEditor(ritual: nil) } }
    }
}

struct EvolutionContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var contemplating: Bool
    @Binding var showsShare: Bool
    @Binding var editingRitual: Ritual?
    @Binding var newRitual: Bool

    var body: some View {
        let evolution = model.evolution
        VStack(alignment: .leading, spacing: Space.xxl) {
            // Hero: the entity
            VStack(alignment: .leading, spacing: Space.m) {
                HStack {
                    Eyebrow(L("evolution.eyebrow"))
                    Spacer()
                    Button { showsShare = true } label: { Image(systemName: "square.and.arrow.up").frame(width: minimumTapTarget, height: minimumTapTarget) }
                        .buttonStyle(.plain).foregroundStyle(Palette.ink)
                        .accessibilityLabel(L("share.title"))
                }
                .padding(.top, Space.s)
                Button { contemplating = true } label: {
                    EvolutionOrganism(OrganismParameters(evolution))
                        .frame(height: 360)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityHint(L("evolution.contemplate.hint"))
                // Stage and active days side by side; stacked at accessibility sizes.
                let stacked = typeSize.isAccessibilitySize
                let header = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                header {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(L("evolution.stageNumber", evolution.stage.rawValue + 1)).textStyle(.eyebrow).foregroundStyle(Palette.accent)
                        Text(evolution.stage.title).textStyle(.hero).foregroundStyle(Palette.ink)
                            .lineLimit(1).minimumScaleFactor(0.55)
                    }
                    .layoutPriority(1)
                    if !stacked { Spacer() }
                    VStack(alignment: stacked ? .leading : .trailing, spacing: 2) {
                        Numeral("\(evolution.totalActiveDays)", size: 40, weight: .light).foregroundStyle(Palette.ink)
                        Text(L("evolution.activeDays")).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                            .multilineTextAlignment(stacked ? .leading : .trailing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: stacked ? .infinity : 130, alignment: stacked ? .leading : .trailing)
                }
                Text(evolution.stage.meaning).textStyle(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                StageTrack(stage: evolution.stage, progress: evolution.stageProgress)
                Text(L("evolution.disclaimer")).textStyle(.caption).foregroundStyle(Palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
            }

            TimeBankSection()
            ScreenTimeSection()
            RitualsSection(editingRitual: $editingRitual, newRitual: $newRitual)
            ProgramsSection()
        }
        .padding(.horizontal, Space.margin)
    }
}

/// Five stages as a line of growing marks.
struct StageTrack: View {
    let stage: EvolutionStage
    let progress: Double
    var body: some View {
        HStack(spacing: 6) {
            ForEach(EvolutionStage.allCases, id: \.self) { s in
                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Palette.hairlineStrong)
                            Capsule().fill(Palette.accent)
                                .frame(width: s < stage ? geo.size.width : (s == stage ? geo.size.width * max(0.04, progress) : 0))
                        }
                    }
                    .frame(height: 3)
                    Text(s.title).scaledFont(size: 9, weight: .semibold, relativeTo: .caption2, maxScale: 1.5).tracking(0.8).textCase(.uppercase)
                        .foregroundStyle(s <= stage ? Palette.ink : Palette.inkTertiary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(L("evolution.track.a11y", stage.title, Int(progress * 100)))
    }
}

// MARK: - Time Bank

struct TimeBankSection: View {
    @Environment(AppModel.self) private var model
    @State private var range: BankRange = .week

    enum BankRange: String, CaseIterable { case week, month }

    var body: some View {
        let summary = range == .week ? model.weekBank : model.timeBank(TimeBank.month(containing: model.now))
        let previous = range == .week ? model.previousWeekBank : model.timeBank(TimeBank.month(containing: Calendar.current.date(byAdding: .month, value: -1, to: model.now) ?? model.now))
        VStack(alignment: .leading, spacing: Space.l) {
            SectionHeader(eyebrow: L("timebank.eyebrow"), title: L("timebank.title"))
            ExSegmented(selection: $range, options: [(BankRange.week, L("timebank.week")), (BankRange.month, L("timebank.month"))])
                .frame(width: 200)

            VStack(alignment: .leading, spacing: Space.xs) {
                Text(range == .week ? L("timebank.headline.week") : L("timebank.headline.month")).textStyle(.callout).foregroundStyle(Palette.inkSecondary)
                HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                    Numeral(Format.hours(summary.totalMinutes), size: 84).foregroundStyle(Palette.accent)
                    Text(L("timebank.hoursInYourself")).textStyle(.title).foregroundStyle(Palette.ink)
                }
                comparison(summary, previous)
            }
            .accessibilityElement(children: .combine)

            BucketComposition(summary: summary)

            if range == .week {
                WeekBars(summary: summary)
                    .frame(height: 150)
            }

            VStack(alignment: .leading, spacing: Space.xs) {
                metricLine(L("timebank.offline"), summary.offlineSeconds, note: nil)
                metricLine(L("timebank.activities"), summary.activitySeconds, note: summary.activityWithOfflineSeconds > 0 ? L("timebank.overlap", Format.duration(seconds: summary.activityWithOfflineSeconds)) : nil)
                Rule()
                metricLine(L("timebank.measured"), summary.measuredSeconds, note: nil)
                metricLine(L("timebank.declared"), summary.declaredSeconds, note: nil)
                Text(L("timebank.noDoubleCount")).textStyle(.caption).foregroundStyle(Palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func comparison(_ current: TimeBankSummary, _ previous: TimeBankSummary) -> some View {
        let diff = current.totalMinutes - previous.totalMinutes
        let text: String
        if previous.totalMinutes == 0 { text = L("timebank.compare.first") }
        else if diff >= 0 { text = L("timebank.compare.more", Format.duration(minutes: diff)) }
        else { text = L("timebank.compare.less", Format.duration(minutes: -diff)) }
        return Text(text).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
    }

    private func metricLine(_ label: String, _ seconds: TimeInterval, note: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).textStyle(.callout).foregroundStyle(Palette.ink)
                if let note { Text(note).textStyle(.caption).foregroundStyle(Palette.inkTertiary) }
            }
            Spacer()
            Text(Format.duration(seconds: seconds)).textStyle(.callout).monospacedDigit().foregroundStyle(Palette.ink)
        }
        .accessibilityElement(children: .combine)
    }
}

struct BucketValue: Identifiable {
    var id: TimeBankBucket { bucket }
    let bucket: TimeBankBucket
    let seconds: TimeInterval
}

/// Proportional strata of how the time was invested — original, not a pie.
struct BucketComposition: View {
    let summary: TimeBankSummary
    var body: some View {
        let buckets = TimeBankBucket.allCases.compactMap { b -> BucketValue? in
            let v = summary.byBucket[b] ?? 0
            return v >= 60 ? BucketValue(bucket: b, seconds: v) : nil
        }.sorted { $0.seconds > $1.seconds }
        let total = max(1, buckets.reduce(0) { $0 + $1.seconds })
        VStack(alignment: .leading, spacing: Space.m) {
            if buckets.isEmpty {
                Text(L("timebank.empty")).textStyle(.callout).foregroundStyle(Palette.inkTertiary)
            } else {
                GeometryReader { geo in
                    HStack(spacing: 3) {
                        ForEach(buckets) { item in
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(item.bucket.hue)
                                .frame(width: max(4, (geo.size.width - CGFloat(buckets.count - 1) * 3) * CGFloat(item.seconds / total)))
                        }
                    }
                }
                .frame(height: 28)
                .accessibilityHidden(true)
                VStack(spacing: Space.xs) {
                    ForEach(buckets) { item in
                        HStack(spacing: Space.s) {
                            RoundedRectangle(cornerRadius: 2).fill(item.bucket.hue).frame(width: 10, height: 10)
                            Text(item.bucket.title).textStyle(.callout).foregroundStyle(Palette.ink)
                            Spacer()
                            Text(Format.duration(seconds: item.seconds)).textStyle(.callout).monospacedDigit().foregroundStyle(Palette.inkSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}

struct WeekBars: View {
    let summary: TimeBankSummary
    @Environment(\.colorScheme) private var scheme
    @ExScaledMetric(relativeTo: .caption2) private var axisScale: CGFloat = 1
    private var axisSize: CGFloat { 10 * min(axisScale, 1.6) }

    var body: some View {
        let start = DayKey(summary.window.start)
        let days = (0..<7).map { start.adding(days: $0) }
        // Plotted by index: one-letter weekday names repeat (T/T, S/S in English)
        // and would merge as chart categories.
        Chart(Array(days.enumerated()), id: \.offset) { index, day in
            BarMark(
                x: .value("Day", index),
                y: .value("Minutes", (summary.byDay[day] ?? 0) / 60),
                width: .fixed(14)
            )
            .foregroundStyle(scheme == .dark ? Palette.growth : Palette.growth600)
            .clipShape(Capsule())
            // Bars are plotted by index; VoiceOver must hear the day, not "0".
            .accessibilityLabel(Format.fullWeekday(day.startDate()))
            .accessibilityValue(Format.duration(minutes: Int(((summary.byDay[day] ?? 0) / 60).rounded())))
        }
        .chartXScale(domain: -0.5...6.5)
        .chartYAxis {
            AxisMarks(position: .trailing) { _ in
                AxisGridLine().foregroundStyle(Palette.hairline)
                AxisValueLabel().font(.system(size: axisSize)).foregroundStyle(Palette.inkTertiary)
            }
        }
        .chartXAxis {
            AxisMarks(values: Array(0..<7)) { value in
                AxisValueLabel {
                    if let i = value.as(Int.self), days.indices.contains(i) {
                        Text(Format.shortWeekday(days[i].startDate()))
                    }
                }
                .font(.system(size: axisSize, weight: .semibold))
                .foregroundStyle(Palette.inkSecondary)
            }
        }
        .accessibilityLabel(L("timebank.chart.a11y"))
    }
}

extension Format {
    static func fullWeekday(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = L10n.locale
        f.setLocalizedDateFormatFromTemplate("EEEE")
        return f.string(from: date)
    }

    static func shortWeekday(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = L10n.locale
        f.setLocalizedDateFormatFromTemplate("EEEEE")
        return f.string(from: date)
    }
}

// MARK: - Screen time reference (declared / estimated)

struct ScreenTimeSection: View {
    @Environment(AppModel.self) private var model
    @State private var editing = false
    @State private var checkIn: Double = 180

    var body: some View {
        if let reference = model.state.screenTime {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionHeader(eyebrow: L("screentime.eyebrow"), title: L("screentime.title"))
                HStack(alignment: .top, spacing: Space.m) {
                    value(Format.duration(minutes: reference.declaredDailyMinutes), L("screentime.baseline"))
                    value(Format.duration(minutes: reference.targetDailyMinutes), L("screentime.target"))
                    if let estimate = ScreenTimeMath.estimatedDailyReduction(baseline: reference.declaredDailyMinutes, checkIns: model.state.screenTimeCheckIns) {
                        value(estimate >= 0 ? "−" + Format.duration(minutes: estimate) : "+" + Format.duration(minutes: -estimate), L("screentime.estimate"))
                    }
                }
                Text(L("screentime.explain")).textStyle(.caption).foregroundStyle(Palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
                if editing {
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text(L("screentime.checkin.question")).textStyle(.callout).foregroundStyle(Palette.ink)
                        Text(Format.duration(minutes: Int(checkIn))).textStyle(.title).foregroundStyle(Palette.ink)
                        TickSlider(value: $checkIn, range: 15...600, step: 15, accessibilityLabel: L("screentime.checkin.question"), accessibilityValue: { Format.duration(minutes: Int($0)) })
                        Button(L("common.save")) { model.addScreenTimeCheckIn(minutes: Int(checkIn)); editing = false }
                            .buttonStyle(ExButtonStyle(.secondary, fullWidth: false))
                    }
                } else {
                    Button(L("screentime.checkin")) { checkIn = Double(model.state.screenTimeCheckIns.last?.dailyMinutes ?? reference.declaredDailyMinutes); editing = true }
                        .buttonStyle(.exQuiet)
                }
            }
        }
    }

    private func value(_ v: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).scaledFont(size: 22, weight: .light, relativeTo: .title2, maxScale: 1.6).monospacedDigit().foregroundStyle(Palette.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(label).textStyle(.caption).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Contemplation

struct ContemplationView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var showsText = true

    var body: some View {
        ZStack {
            Palette.obsidian.ignoresSafeArea()
            EvolutionOrganism(OrganismParameters(model.evolution))
                .padding(Space.l)
                .onTapGesture { withAnimation(Motion.fade) { showsText.toggle() } }
            VStack {
                HStack {
                    Spacer()
                    IconButton("xmark", label: L("common.close")) { dismiss() }
                }
                Spacer()
                if showsText {
                    Text(L("evolution.contemplate.text")).textStyle(.title).foregroundStyle(Palette.bone.opacity(0.75)).multilineTextAlignment(.center)
                        .transition(.opacity)
                }
            }
            .padding(Space.margin)
        }
        .environment(\.colorScheme, .dark)
    }
}
