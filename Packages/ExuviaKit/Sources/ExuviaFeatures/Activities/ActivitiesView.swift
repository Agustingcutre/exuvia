import SwiftUI
import ExuviaCore
import ExuviaDesign

/// ACTIVITIES — an editorial collection, not an admin list.
struct ActivitiesView: View {
    @Environment(AppModel.self) private var model
    @State private var filter = ActivityFilter()
    @State private var showsFilters = false
    @State private var showsGenerator = false

    var body: some View {
        ExScrollView {
            ActivitiesContent(filter: $filter, showsFilters: $showsFilters, showsGenerator: $showsGenerator)
                .padding(.bottom, Space.xxl)
        }
        .exScreenBackground()
        .exHideNavigationBar()
        .navigationDestination(for: GuidedActivity.self) { ActivityDetailView(activity: $0) }
        .navigationDestination(for: ActivityCollection.self) { CollectionDetailView(collection: $0) }
        .sheet(isPresented: $showsFilters) {
            FilterSheet(filter: $filter).presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showsGenerator) {
            NavigationStack { SessionGeneratorView() }
        }
    }
}

struct ActivitiesContent: View {
    @Environment(AppModel.self) private var model
    @Binding var filter: ActivityFilter
    @Binding var showsFilters: Bool
    @Binding var showsGenerator: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            VStack(alignment: .leading, spacing: Space.s) {
                Eyebrow(L("activities.eyebrow"))
                Text(L("activities.title")).textStyle(.display).foregroundStyle(Palette.ink)
            }
            .padding(.top, Space.l)
            .padding(.horizontal, Space.margin)

            categoryRail

            if filter.isEmpty {
                featured
                timeShelf
                ForEach(model.library.collections.prefix(4)) { collection in
                    CollectionShelf(collection: collection)
                }
                generatorEntry
                favoritesAndHistory
                ForEach(model.library.collections.dropFirst(4)) { collection in
                    CollectionShelf(collection: collection)
                }
            } else {
                filteredResults
            }
            if model.library.isAnyContentPendingReview {
                NoticeBanner(systemImage: "checkmark.seal", text: L("content.pendingReview"))
                    .padding(.horizontal, Space.margin)
            }
        }
    }

    private var categoryRail: some View {
        ExScrollView(.horizontal) {
            HStack(spacing: Space.xs) {
                Button { showsFilters = true } label: {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 15, weight: .medium))
                        .frame(width: minimumTapTarget, height: minimumTapTarget)
                        .foregroundStyle(filter.isEmpty ? Palette.ink : Palette.onAccent)
                        .background(Circle().fill(filter.isEmpty ? AnyShapeStyle(Palette.surface) : AnyShapeStyle(Palette.accentFill)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("filters.title"))
                ForEach(ActivityCategory.allCases) { category in
                    Chip(category.title, isSelected: filter.categories.contains(category)) {
                        if filter.categories.contains(category) { filter.categories.remove(category) } else { filter.categories = [category] }
                    }
                }
            }
            .padding(.horizontal, Space.margin)
        }
    }

    @ViewBuilder private var featured: some View {
        let dayIndex = (model.today.day + model.today.month * 31) % max(1, model.library.activities.count)
        let activity = model.library.activities.filter { !$0.isPremium || model.isPlus }[safe: dayIndex % max(1, model.library.activities.filter { !$0.isPremium || model.isPlus }.count)]
        if let activity {
            NavigationLink(value: activity) {
                VStack(alignment: .leading, spacing: Space.m) {
                    CoverArt(category: activity.category, seed: activity.artSeed)
                        .frame(height: 300)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
                    Eyebrow(L("activities.featured"))
                    Text(activity.title.text).textStyle(.display).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                    Text(activity.subtitle.text).textStyle(.body).foregroundStyle(Palette.inkSecondary)
                    ActivityMeta(activity: activity)
                }
                .padding(.horizontal, Space.margin)
            }
            .buttonStyle(.plain)
        }
    }

    private var timeShelf: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader(eyebrow: L("activities.byTime.eyebrow"), title: L("activities.byTime.title"))
                .padding(.horizontal, Space.margin)
            HStack(spacing: Space.s) {
                ForEach([5, 10, 20, 30], id: \.self) { minutes in
                    Button {
                        filter.maxMinutes = minutes
                    } label: {
                        VStack(spacing: 0) {
                            Numeral("\(minutes)", size: 34, weight: .light).foregroundStyle(Palette.ink)
                            Text(L("unit.min")).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 76)
                        .background(RoundedRectangle(cornerRadius: Radius.m, style: .continuous).strokeBorder(Palette.hairlineStrong, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("activities.byTime.a11y", minutes))
                }
            }
            .padding(.horizontal, Space.margin)
        }
    }

    private var generatorEntry: some View {
        Button { showsGenerator = true } label: {
            HStack(spacing: Space.m) {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Eyebrow(L("generator.eyebrow"), color: Palette.accent)
                    Text(L("generator.title")).textStyle(.title).foregroundStyle(Palette.ink)
                    Text(L("generator.subtitle")).textStyle(.callout).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: model.isPlus ? "arrow.right" : "lock").foregroundStyle(Palette.accent)
            }
            .padding(Space.l)
            .background(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).fill(Palette.forestSurface))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Space.margin)
    }

    @ViewBuilder private var favoritesAndHistory: some View {
        let favorites = model.library.activities.filter { model.state.preferences.favoriteActivityIds.contains($0.id) }
        let recentIds = Array(NSOrderedSet(array: model.state.activitySessions.sorted { $0.startedAt > $1.startedAt }.map(\.activityId))).compactMap { $0 as? String }
        let recent = recentIds.prefix(6).compactMap { model.library.activity($0) }
        if !favorites.isEmpty {
            Shelf(eyebrow: L("activities.favorites.eyebrow"), title: L("activities.favorites.title"), activities: favorites)
        }
        if !recent.isEmpty {
            Shelf(eyebrow: L("activities.history.eyebrow"), title: L("activities.history.title"), activities: Array(recent))
        }
    }

    @ViewBuilder private var filteredResults: some View {
        let results = model.library.activities.filter { filter.matches($0, language: L10n.language) }
        VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Text(L("activities.results", results.count)).textStyle(.callout).foregroundStyle(Palette.inkSecondary)
                Spacer()
                Button(L("filters.clear")) { filter = ActivityFilter() }.buttonStyle(.exQuiet)
            }
            if results.isEmpty {
                EmptyStateView(title: L("activities.empty.title"), message: L("activities.empty.body"), actionTitle: L("filters.clear")) { filter = ActivityFilter() }
            }
            ForEach(results) { activity in
                NavigationLink(value: activity) { ActivityRow(activity: activity, reason: nil) }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Space.margin)
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

struct CollectionShelf: View {
    let collection: ActivityCollection
    @Environment(AppModel.self) private var model
    var body: some View {
        let activities = collection.activityIds.compactMap { model.library.activity($0) }
        Shelf(eyebrow: collection.subtitle.text, title: collection.title.text, activities: activities, collection: collection)
    }
}

struct Shelf: View {
    let eyebrow: String
    let title: String
    let activities: [GuidedActivity]
    var collection: ActivityCollection? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Eyebrow(eyebrow)
                    Text(title).textStyle(.title).foregroundStyle(Palette.ink)
                }
                Spacer()
                if let collection {
                    NavigationLink(value: collection) { Text(L("common.all")).textStyle(.button).foregroundStyle(Palette.accent) }
                }
            }
            .padding(.horizontal, Space.margin)
            ExScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Space.m) {
                    ForEach(activities) { activity in
                        NavigationLink(value: activity) { ActivityTile(activity: activity) }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Space.margin)
            }
        }
    }
}

/// Portrait tile with generative cover — sizes vary by duration to avoid a
/// monotonous grid of identical cards.
struct ActivityTile: View {
    let activity: GuidedActivity
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            CoverArt(category: activity.category, seed: activity.artSeed)
                .frame(width: 176, height: activity.minutes >= 20 ? 228 : 196)
                .clipShape(RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if activity.isPremium && !model.isPlus {
                        Text("PLUS").scaledFont(size: 10, weight: .bold, relativeTo: .caption2, maxScale: 1.6).tracking(1.4)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Capsule().fill(Palette.obsidian.opacity(0.7)))
                            .foregroundStyle(Palette.growth)
                            .padding(Space.s)
                    }
                }
            Text(activity.title.text).textStyle(.headline).foregroundStyle(Palette.ink).lineLimit(2).multilineTextAlignment(.leading)
            Text("\(activity.category.title) · \(Format.duration(minutes: activity.minutes))").textStyle(.caption).foregroundStyle(Palette.inkSecondary)
        }
        .frame(width: 176, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct ActivityRow: View {
    let activity: GuidedActivity
    let reason: RecommendationReason?
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At accessibility sizes the decorative cover goes and titles wrap instead of truncating.
        let large = typeSize.isAccessibilitySize
        HStack(spacing: Space.m) {
            if !large {
                CoverArt(category: activity.category, seed: activity.artSeed, showsGlyph: false)
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
                    .overlay { CategoryGlyph(activity.category).foregroundStyle(activity.category.hue).padding(20) }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(activity.title.text).textStyle(.headline).foregroundStyle(Palette.ink).lineLimit(large ? nil : 1)
                    .fixedSize(horizontal: false, vertical: large)
                Text(reason?.title ?? "\(activity.category.title) · \(activity.level.title)").textStyle(.caption).foregroundStyle(Palette.inkSecondary).lineLimit(large ? nil : 1)
                    .fixedSize(horizontal: false, vertical: large)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(activity.minutes)").scaledFont(size: 22, weight: .light, relativeTo: .title2, maxScale: 1.6).monospacedDigit().foregroundStyle(Palette.ink)
                Text(L("unit.min")).textStyle(.caption).foregroundStyle(Palette.inkTertiary)
            }
            if activity.isPremium && !model.isPlus {
                Image(systemName: "lock").font(.system(size: 12)).foregroundStyle(Palette.inkTertiary)
            }
        }
        .padding(.vertical, Space.xs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct ActivityMeta: View {
    let activity: GuidedActivity
    var body: some View {
        HStack(spacing: Space.l) {
            meta(L("meta.duration"), Format.duration(minutes: activity.minutes))
            meta(L("meta.level"), activity.level.title)
            meta(L("meta.intensity"), activity.intensity.title)
        }
    }
    private func meta(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Eyebrow(label, color: Palette.inkTertiary)
            Text(value).textStyle(.callout).foregroundStyle(Palette.ink)
        }
        .accessibilityElement(children: .combine)
    }
}

struct CollectionDetailView: View {
    let collection: ActivityCollection
    @Environment(AppModel.self) private var model
    var body: some View {
        ExScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                Eyebrow(collection.subtitle.text)
                Text(collection.title.text).textStyle(.display).foregroundStyle(Palette.ink)
                ForEach(collection.activityIds.compactMap { model.library.activity($0) }) { activity in
                    NavigationLink(value: activity) { ActivityRow(activity: activity, reason: nil) }.buttonStyle(.plain)
                    Rule()
                }
            }
            .padding(Space.margin)
        }
        .exScreenBackground()
    }
}

// MARK: - Filters

struct FilterSheet: View {
    @Binding var filter: ActivityFilter
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ExScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    group(L("filters.category")) {
                        ForEach(ActivityCategory.allCases) { c in
                            Chip(c.title, isSelected: filter.categories.contains(c)) { toggle(&filter.categories, c) }
                        }
                    }
                    group(L("filters.duration")) {
                        ForEach([5, 10, 15, 20, 30, 60], id: \.self) { m in
                            Chip(L("filters.upTo", m), isSelected: filter.maxMinutes == m) { filter.maxMinutes = filter.maxMinutes == m ? nil : m }
                        }
                    }
                    group(L("filters.level")) {
                        ForEach(Level.allCases, id: \.self) { l in
                            Chip(l.title, isSelected: filter.levels.contains(l)) { toggle(&filter.levels, l) }
                        }
                    }
                    group(L("filters.intensity")) {
                        ForEach(Intensity.allCases, id: \.self) { i in
                            Chip(i.title, isSelected: filter.intensities.contains(i)) { toggle(&filter.intensities, i) }
                        }
                    }
                    group(L("filters.equipment")) {
                        Chip(L("filters.myEquipment"), isSelected: filter.availableEquipment != nil) {
                            filter.availableEquipment = filter.availableEquipment == nil ? model.state.preferences.activity.equipment : nil
                        }
                        Chip(L("equipment.none"), isSelected: filter.availableEquipment == [.none]) {
                            filter.availableEquipment = filter.availableEquipment == [.none] ? nil : [.none]
                        }
                    }
                    group(L("filters.goal")) {
                        ForEach(PersonalGoalKind.allCases) { g in
                            Chip(g.title, isSelected: filter.goal == g) { filter.goal = filter.goal == g ? nil : g }
                        }
                    }
                    Toggle(L("filters.freeOnly"), isOn: $filter.freeOnly).tint(Palette.accent).textStyle(.body)
                }
                .padding(Space.margin)
            }
            .exScreenBackground()
            .navigationTitle(L("filters.title"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("filters.clear")) { filter = ActivityFilter() } }
                ToolbarItem(placement: .confirmationAction) { Button(L("common.done")) { dismiss() } }
            }
        }
    }

    private func toggle<T: Hashable>(_ set: inout Set<T>, _ value: T) {
        if set.contains(value) { set.remove(value) } else { set.insert(value) }
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Eyebrow(title)
            FlowLayout { content() }
        }
    }
}
