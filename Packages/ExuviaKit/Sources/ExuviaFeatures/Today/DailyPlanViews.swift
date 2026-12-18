import SwiftUI
import ExuviaCore
import ExuviaDesign

/// ADAPTIVE DAILY PLAN (§22): an optional sketch of the day. Every moment can be
/// changed, moved, turned into rest or removed; moments that went by without
/// being done simply disappear. Nothing here is an obligation.
struct DailyPlanCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded: UUID?

    init(expanded: UUID? = nil) {
        _expanded = State(initialValue: expanded)
    }

    var body: some View {
        if let plan = model.todayPlan {
            if plan.isHidden {
                Button { model.setTodayPlanHidden(false) } label: {
                    HStack(spacing: Space.xs) {
                        Image(systemName: "sun.horizon").foregroundStyle(Palette.inkTertiary)
                        Text(L("plan.hidden")).textStyle(.callout).foregroundStyle(Palette.inkSecondary)
                        Text(L("plan.show")).textStyle(.callout).foregroundStyle(Palette.accent)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: minimumTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                let visible = plan.ordered.filter { model.planStatus($0, in: plan) != .passed }
                if !visible.isEmpty {
                    content(plan, visible)
                }
            }
        }
    }

    private func content(_ plan: DailyPlan, _ visible: [PlanSlot]) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader(eyebrow: L("plan.eyebrow"), title: L("plan.title"))
            VStack(spacing: 0) {
                ForEach(Array(visible.enumerated()), id: \.element.id) { index, slot in
                    PlanSlotRow(plan: plan, slot: slot, isLast: index == visible.count - 1, isExpanded: expanded == slot.id) {
                        withAnimation(Motion.respecting(reduceMotion, Motion.snappy)) { expanded = expanded == slot.id ? nil : slot.id }
                    }
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Text(L("plan.footer")).textStyle(.caption).foregroundStyle(Palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(L("plan.hide")) { model.setTodayPlanHidden(true) }
                    .buttonStyle(ExButtonStyle(.quiet, fullWidth: false))
            }
        }
        .padding(Space.l)
        .background(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).fill(Palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
        .onAppear { model.keepTodayPlan() }
    }
}

struct PlanSlotRow: View {
    let plan: DailyPlan
    let slot: PlanSlot
    let isLast: Bool
    let isExpanded: Bool
    let toggle: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let status = model.planStatus(slot, in: plan)
        let activity = slot.activityId.flatMap { model.library.activity($0) }
        HStack(alignment: .top, spacing: Space.m) {
            marker(status)
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Eyebrow(slot.part.title, color: status == .now ? Palette.accent : Palette.inkTertiary)
                    Spacer(minLength: Space.s)
                }
                summary(activity, status: status)
                if isExpanded {
                    PlanSlotEditor(slot: slot)
                        .padding(.top, Space.xs)
                        .transition(.opacity)
                }
            }
            .padding(.bottom, isLast ? 0 : Space.l)
        }
    }

    @ViewBuilder
    private func summary(_ activity: GuidedActivity?, status: PlanSlotStatus) -> some View {
        let text = VStack(alignment: .leading, spacing: 2) {
            Text(title(activity)).textStyle(.headline)
                .foregroundStyle(status == .done || slot.item == .rest ? Palette.inkSecondary : Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(detail(activity, status: status)).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        // At accessibility sizes the buttons go under the words, so titles never break mid-word.
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Space.xs) {
                text
                HStack(spacing: Space.s) { buttons(activity, status: status) }
            }
        } else {
            HStack(alignment: .center, spacing: Space.s) {
                text
                Spacer(minLength: 0)
                buttons(activity, status: status)
            }
        }
    }

    @ViewBuilder
    private func buttons(_ activity: GuidedActivity?, status: PlanSlotStatus) -> some View {
            if status != .done { startButton(activity) }
            Button(action: toggle) {
                Image(systemName: isExpanded ? "chevron.up" : "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.inkSecondary)
                    .frame(width: minimumTapTarget, height: minimumTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isExpanded ? L("plan.edit.close") : L("plan.edit.a11y", title(activity)))
    }

    @ViewBuilder
    private func startButton(_ activity: GuidedActivity?) -> some View {
        switch slot.item {
        case .activity:
            if let activity {
                Button { router.startActivity(activity, model: model) } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.onAccent)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Palette.accentFill))
                        .frame(width: minimumTapTarget, height: minimumTapTarget)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("plan.start.a11y", activity.title.text))
            }
        case .offline(let minutes):
            Button { router.route = .offlineSetup(.custom, activity: nil, minutes: minutes) } label: {
                Image(systemName: "moon.zzz")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 36, height: 36)
                    .background(Circle().strokeBorder(Palette.hairlineStrong, lineWidth: 1))
                    .frame(width: minimumTapTarget, height: minimumTapTarget)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("plan.offline.start.a11y", Format.duration(minutes: minutes)))
        case .rest:
            EmptyView()
        }
    }

    private func marker(_ status: PlanSlotStatus) -> some View {
        VStack(spacing: 0) {
            ZStack {
                switch status {
                case .done:
                    Circle().fill(Palette.accentFill)
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Palette.onAccent)
                case .now:
                    Circle().strokeBorder(Palette.accent, lineWidth: 1.5)
                    Circle().fill(Palette.accent).padding(6)
                default:
                    Circle().strokeBorder(Palette.hairlineStrong, lineWidth: 1.2)
                }
            }
            .frame(width: 20, height: 20)
            if !isLast {
                Rectangle().fill(Palette.hairline).frame(width: 1).frame(maxHeight: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func title(_ activity: GuidedActivity?) -> String {
        switch slot.item {
        case .activity: return activity?.title.text ?? L("plan.unavailable")
        case .offline(let minutes): return L("plan.offline.title", Format.duration(minutes: minutes))
        case .rest: return L("plan.rest.title")
        }
    }

    private func detail(_ activity: GuidedActivity?, status: PlanSlotStatus) -> String {
        if status == .done { return L("plan.done") }
        if let activity { return "\(Format.duration(minutes: activity.minutes)) · \(slot.reason.title)" }
        return slot.reason.title
    }
}

/// Inline editing: move to another moment, change, rest or remove. Plain buttons,
/// no menus, so it reads the same with VoiceOver and at large text sizes.
struct PlanSlotEditor: View {
    let slot: PlanSlot
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if typeSize.isAccessibilitySize {
                // A segmented control would truncate the names; one chip per moment instead.
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(L("plan.edit.move")).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                    ForEach(PlanPart.allCases) { part in
                        Chip(part.title, isSelected: part == slot.part) { model.movePlanSlot(slot.id, to: part) }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(L("plan.edit.move"))
            } else {
                ExSegmented(selection: Binding(get: { slot.part }, set: { model.movePlanSlot(slot.id, to: $0) }),
                            options: PlanPart.allCases.map { ($0, $0.title) })
                    .accessibilityLabel(L("plan.edit.move"))
            }
            // Chips keep their words whole: in a row when they fit, stacked when they don't.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.xs) { primaryActions; remove }
                VStack(alignment: .leading, spacing: Space.xs) {
                    HStack(spacing: Space.xs) { primaryActions }
                    remove
                }
                VStack(alignment: .leading, spacing: Space.xs) { primaryActions; remove }
            }
        }
    }

    @ViewBuilder
    private var primaryActions: some View {
        switch slot.item {
        case .activity:
            if !slot.alternatives.isEmpty {
                Chip(L("plan.edit.change"), isSelected: false, systemImage: "arrow.triangle.2.circlepath") { model.changePlanSlot(slot.id) }
            }
            Chip(L("plan.edit.rest"), isSelected: false, systemImage: "leaf") { model.restPlanSlot(slot.id) }
        case .rest:
            if !slot.alternatives.isEmpty {
                Chip(L("plan.edit.bringBack"), isSelected: false, systemImage: "arrow.uturn.backward") { model.changePlanSlot(slot.id) }
            }
        case .offline:
            EmptyView()
        }
    }

    private var remove: some View {
        Chip(L("plan.edit.remove"), isSelected: false, systemImage: "minus.circle") { model.removePlanSlot(slot.id) }
    }
}
