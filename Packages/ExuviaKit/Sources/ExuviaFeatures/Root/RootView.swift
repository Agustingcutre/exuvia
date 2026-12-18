import SwiftUI
import ExuviaCore
import ExuviaDesign

public enum MainTab: String, CaseIterable, Hashable {
    case today, activities, offline, evolution
}

/// Routes presented above the tabs (player, OFFLINE session, paywall...).
public enum Route: Identifiable, Equatable {
    case player(GuidedActivity, withOffline: Bool)
    case resumePlayer
    case offlineSetup(OfflineModeKind?, activity: GuidedActivity?, minutes: Int? = nil)
    case offlineActive
    case paywall(source: String)
    public var id: String {
        switch self {
        case .player(let a, let o): return "player-\(a.id)-\(o)"
        case .resumePlayer: return "resume"
        case .offlineSetup(let m, let a, let minutes): return "offline-setup-\(m?.rawValue ?? "")-\(a?.id ?? "")-\(minutes ?? 0)"
        case .offlineActive: return "offline-active"
        case .paywall(let s): return "paywall-\(s)"
        }
    }
}

/// Shared navigation state so any screen can reach OFFLINE or the player in ≤ 2 taps.
@MainActor
@Observable
public final class Router {
    public var tab: MainTab = .today
    public var route: Route?
    public var showsProfile = false
    public init() {}

    public func startActivity(_ activity: GuidedActivity, withOffline: Bool = false, model: AppModel) {
        if model.canStart(activity) {
            route = .player(activity, withOffline: withOffline)
        } else {
            route = .paywall(source: "activity")
        }
    }
}

public struct RootView: View {
    @State private var model: AppModel
    @State private var router = Router()
    @State private var showsSplash = true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: AppModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        ZStack {
            if !model.state.onboarding.isComplete {
                OnboardingFlow()
                    .transition(.opacity)
            } else {
                MainTabView()
                    .transition(.opacity)
            }
            if showsSplash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .environment(model)
        .environment(router)
        .preferredColorScheme(model.appearance == .system ? nil : (model.appearance == .dark ? .dark : .light))
        .tint(Palette.accent)
        .task {
            await model.onLaunch()
            try? await Task.sleep(nanoseconds: reduceMotion ? 300_000_000 : 1_400_000_000)
            withAnimation(Motion.fade) { showsSplash = false }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.reconcile(); await model.syncWellness() } }
        }
        .animation(Motion.gentle, value: model.state.onboarding.isComplete)
    }
}

/// Launch animation: the shell opens and the seed rises.
struct SplashView: View {
    @State private var openState = false
    @Environment(\.exStaticRendering) private var isStatic
    private var open: Bool { openState || isStatic }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Palette.obsidian.ignoresSafeArea()
            VStack(spacing: Space.xl) {
                ZStack {
                    ExuviaShell()
                        .trim(from: 0, to: open ? 1 : 0.02)
                        .stroke(Palette.bone, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                    ExuviaSeed()
                        .fill(Palette.growth)
                        .offset(y: open ? 0 : 18)
                        .opacity(open ? 1 : 0)
                }
                .frame(width: 84, height: 84)
                Text("EXUVIA")
                    .font(.system(size: 15, weight: .light))
                    .tracking(9)
                    .foregroundStyle(Palette.bone.opacity(open ? 1 : 0))
            }
        }
        .onAppear {
            if reduceMotion { openState = true } else { withAnimation(.easeOut(duration: 1.1)) { openState = true } }
        }
        .accessibilityElement()
        .accessibilityLabel("EXUVIA")
    }
}

struct MainTabView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        ZStack(alignment: .bottom) {
            Group {
                switch router.tab {
                case .today: NavigationStack { TodayView() }
                case .activities: NavigationStack { ActivitiesView() }
                case .offline: NavigationStack { OfflineHomeView() }
                case .evolution: NavigationStack { EvolutionView() }
                }
            }
            .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 64) }
            ExTabBar(selection: $router.tab, offlineActive: model.activeOffline != nil)
        }
        .exFullScreenCover(item: $router.route) { route in
            RouteView(route: route)
                .environment(model)
                .environment(router)
                .preferredColorScheme(model.appearance == .system ? nil : (model.appearance == .dark ? .dark : .light))
        }
        .sheet(isPresented: $router.showsProfile) {
            NavigationStack { ProfileView() }
                .environment(model)
                .environment(router)
        }
        .sheet(item: Binding(get: { model.moment }, set: { model.moment = $0 })) { moment in
            MomentView(moment: moment)
                .environment(model)
                .presentationDetents([.large])
        }
    }
}

struct RouteView: View {
    let route: Route
    @Environment(AppModel.self) private var model

    var body: some View {
        switch route {
        case .player(let activity, let withOffline):
            PlayerContainer(activity: activity, startOffline: withOffline)
        case .resumePlayer:
            if let guided = model.state.inProgressGuidedSession, let activity = model.library.activity(guided.plan.activityId) {
                PlayerContainer(activity: activity, startOffline: false, resume: guided)
            } else {
                Color.clear
            }
        case .offlineSetup(let mode, let activity, let minutes):
            OfflineSetupView(initialMode: mode, pairedActivity: activity, initialMinutes: minutes)
        case .offlineActive:
            OfflineActiveView()
        case .paywall(let source):
            PaywallView(source: source)
        }
    }
}

/// Custom tab bar. OFFLINE sits in the middle as the protagonist: a raised
/// disc with the shell mark that glows while a session is running.
struct ExTabBar: View {
    @Binding var selection: MainTab
    let offlineActive: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            item(.today, title: L("tab.today"), icon: "sun.horizon")
            item(.activities, title: L("tab.activities"), icon: "square.stack")
            offlineItem
            item(.evolution, title: L("tab.evolution"), icon: "circle.hexagonpath")
        }
        .padding(.horizontal, Space.s)
        .padding(.top, Space.xs)
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(alignment: .top) { Rule() }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func item(_ tab: MainTab, title: String, icon: String) -> some View {
        Button {
            selection = tab
            model.haptics.play(.step)
        } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 19, weight: selection == tab ? .semibold : .regular))
                Text(title).font(.system(size: 10, weight: .semibold)).tracking(0.8).textCase(.uppercase)
            }
            .foregroundStyle(selection == tab ? Palette.ink : Palette.inkTertiary)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityShowsLargeContentViewer { Image(systemName: icon); Text(title) }
        .accessibilityLabel(title)
        .accessibilityAddTraits(selection == tab ? [.isButton, .isSelected] : .isButton)
    }

    private var offlineItem: some View {
        Button {
            selection = .offline
            model.haptics.play(.tap)
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(selection == .offline || offlineActive ? AnyShapeStyle(Palette.accentFill) : AnyShapeStyle(Palette.surfaceRaised))
                        .overlay(Circle().strokeBorder(Palette.hairlineStrong, lineWidth: selection == .offline ? 0 : 1))
                        .frame(width: 58, height: 58)
                        .shadow(color: Palette.growth.opacity(offlineActive ? 0.45 : 0), radius: 16)
                    ExuviaShell()
                        .stroke(selection == .offline || offlineActive ? Palette.onAccent : Palette.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                        .frame(width: 26, height: 26)
                    ExuviaSeed()
                        .fill(selection == .offline || offlineActive ? Palette.onAccent : Palette.accent)
                        .frame(width: 26, height: 26)
                }
                .offset(y: -10)
                .padding(.bottom, -10)
                Text(offlineActive ? L("tab.offline.active") : L("tab.offline"))
                    .font(.system(size: 10, weight: .bold)).tracking(1.2)
                    .foregroundStyle(selection == .offline ? Palette.ink : Palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityShowsLargeContentViewer { Text(offlineActive ? L("tab.offline.active") : L("tab.offline")) }
        .accessibilityLabel(offlineActive ? L("tab.offline.active.a11y") : L("tab.offline"))
        .accessibilityAddTraits(selection == .offline ? [.isButton, .isSelected] : .isButton)
    }
}

/// Calm celebration for a new Evolution stage or a completed program.
struct MomentView: View {
    let moment: Moment
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: Space.l) {
            Spacer()
            switch moment {
            case .stageReached(let stage):
                EvolutionOrganism(OrganismParameters(model.evolution))
                    .frame(width: 280, height: 280)
                Eyebrow(L("moment.stage.eyebrow"))
                Text(stage.title).textStyle(.hero).foregroundStyle(Palette.ink)
                Text(stage.meaning).textStyle(.body).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
            case .programCompleted(let id):
                ExuviaMark().frame(width: 80, height: 80)
                Eyebrow(L("moment.program.eyebrow"))
                Text(model.library.program(id)?.title.text ?? "").textStyle(.display).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
                Text(L("moment.program.body")).textStyle(.body).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
            }
            Spacer()
            Button(L("common.continue")) { dismiss() }.buttonStyle(.exPrimary)
        }
        .padding(Space.margin)
        .exScreenBackground()
    }
}
