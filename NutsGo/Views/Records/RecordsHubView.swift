import SwiftUI
import SwiftData
import UIKit

enum RecordsRoute: Hashable {
    case session(UUID)
    case settlement(UUID)
    case analytics
}

enum RecordsSegment: String, CaseIterable, Identifiable {
    case settlement = "settlement"
    case personal = "personal"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .settlement: return L10n.tr("records.segment.settlement", fallback: "Session")
        case .personal: return L10n.tr("records.segment.personal", fallback: "个人战绩")
        }
    }
}

struct RecordsHubView: View {
    let sessions: [GameSession]
    let settlements: [GameSettlement]
    @Binding var segment: RecordsSegment
    @Binding var navigationPath: [RecordsRoute]
    @Binding var pendingSettlement: GameSettlement?
    @Binding var draftSettlementID: UUID?
    let onAddSessionTap: () -> Void
    let onEditSession: (GameSession) -> Void
    let onRequestNewSettlement: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(AppLockManager.self) private var appLock

    @State private var isEditing: Bool = false
    @State private var selectedSessionIDs: Set<UUID> = []
    @State private var selectedSettlementIDs: Set<UUID> = []
    @State private var showBatchDeleteConfirm: Bool = false
    @State private var backgroundDragOffset: CGFloat = 0

    private var visibleSettlements: [GameSettlement] {
        guard let draftID = draftSettlementID else { return settlements }
        return settlements.filter { $0.id != draftID }
    }

    private var currentAllIDs: Set<UUID> {
        switch segment {
        case .personal:
            return Set(sessions.map(\.id))
        case .settlement:
            return Set(visibleSettlements.map(\.id))
        }
    }

    private var currentSelectedIDs: Set<UUID> {
        switch segment {
        case .personal:
            return selectedSessionIDs.intersection(currentAllIDs)
        case .settlement:
            return selectedSettlementIDs.intersection(currentAllIDs)
        }
    }

    private var isAllSelected: Bool {
        !currentAllIDs.isEmpty && currentSelectedIDs.count == currentAllIDs.count
    }

    private var suggestedLocations: [String] {
        SettlementCreationHelper.suggestedLocations(from: settlements)
    }

    private var lastGamePlayerCandidates: [SelectablePlayerCandidate] {
        SettlementCreationHelper.lastGamePlayerCandidates(from: settlements)
    }

    private var otherHistoricalPlayerCandidates: [SelectablePlayerCandidate] {
        SettlementCreationHelper.otherHistoricalPlayerCandidates(from: settlements)
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    Picker(L10n.tr("records.segment_picker", fallback: "记录分类"), selection: Binding(
                        get: { segment },
                        set: { newValue in
                            withAnimation(.snappy(duration: 0.24)) {
                                segment = newValue
                            }
                        }
                    )) {
                        ForEach(RecordsSegment.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: segment) { _, _ in
                        AppTheme.hapticSelection()
                        selectedSessionIDs.removeAll()
                        selectedSettlementIDs.removeAll()
                        if isEditing && currentAllIDs.isEmpty {
                            withAnimation(.snappy(duration: 0.22)) {
                                isEditing = false
                            }
                        }
                    }

                    if !isEditing {
                        Button {
                            AppTheme.hapticImpact()
                            if segment == .personal {
                                onAddSessionTap()
                            } else {
                                onRequestNewSettlement()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                Text(segment == .personal
                                     ? L10n.tr("records.add_personal", fallback: "新增历史战绩")
                                     : L10n.tr("records.add_settlement", fallback: "记录新 Session"))
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(Color.accentColor)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.12))
                            )
                        }
                        .buttonStyle(.plain)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, isEditing ? 8 : 4)
                .background(AppTheme.groupedBackground)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 28, coordinateSpace: .local)
                        .onEnded { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            guard abs(dx) > abs(dy) * 1.4, abs(dx) > 36 else { return }
                            if dx < 0 && segment == .settlement {
                                withAnimation(.snappy(duration: 0.24)) {
                                    segment = .personal
                                }
                            } else if dx > 0 && segment == .personal {
                                withAnimation(.snappy(duration: 0.24)) {
                                    segment = .settlement
                                }
                            }
                        }
                )

                GeometryReader { proxy in
                    let pageWidth = max(proxy.size.width, 1)
                    let baseOffset: CGFloat = segment == .settlement ? 0 : -pageWidth

                    HStack(spacing: 0) {
                        SettlementListContentView(
                            settlements: visibleSettlements,
                            onSelectSettlement: { settlement in
                                navigationPath.append(.settlement(settlement.id))
                            },
                            onRequestNewSettlement: onRequestNewSettlement,
                            onDuplicateSettlement: duplicateSettlement,
                            onDeleteSettlement: deleteSettlement,
                            isEditing: isEditing,
                            selectedSettlementIDs: $selectedSettlementIDs
                        )
                        .frame(width: pageWidth, height: proxy.size.height)
                        .allowsHitTesting(segment == .settlement)
                        .accessibilityHidden(segment != .settlement)

                        HistoryView(
                            sessions: sessions,
                            onAddTap: onAddSessionTap,
                            onSelectSession: { session in
                                navigationPath.append(.session(session.id))
                            },
                            isEditing: isEditing,
                            selectedSessionIDs: $selectedSessionIDs
                        )
                        .frame(width: pageWidth, height: proxy.size.height)
                        .allowsHitTesting(segment == .personal)
                        .accessibilityHidden(segment != .personal)
                    }
                    .offset(x: baseOffset + backgroundDragOffset)
                    .frame(width: pageWidth, height: proxy.size.height, alignment: .leading)
                    .animation(.snappy(duration: 0.26), value: segment)
                    .background(
                        BackgroundSegmentSwipeInstaller(
                            canSwipeLeft: segment == .settlement,
                            canSwipeRight: segment == .personal,
                            isEnabled: navigationPath.isEmpty,
                            onDragChanged: { delta in
                                backgroundDragOffset = delta
                            },
                            onDragEnded: { translationX, velocityX in
                                let threshold = min(pageWidth * 0.22, 84)
                                withAnimation(.snappy(duration: 0.26)) {
                                    if segment == .settlement && (translationX < -threshold || velocityX < -380) {
                                        segment = .personal
                                    } else if segment == .personal && (translationX > threshold || velocityX > 380) {
                                        segment = .settlement
                                    }
                                    backgroundDragOffset = 0
                                }
                            }
                        )
                    )
                }
                .clipped()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(AppTheme.groupedBackground)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isEditing {
                    batchEditBottomBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.22), value: isEditing)
            .appPageNavigationBar(title: L10n.tr("tab.records", fallback: "记录")) {
                Button {
                    AppTheme.hapticSelection()
                    navigationPath.append(.analytics)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.subheadline.weight(.semibold))
                        Text(L10n.tr("records.stats_btn", fallback: "统计"))
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .disabled(isEditing)
                .accessibilityLabel(L10n.tr("records.stats_a11y", fallback: "查看统计"))
            } trailing: {
                Button {
                    AppTheme.hapticSelection()
                    withAnimation(.snappy(duration: 0.22)) {
                        if isEditing {
                            exitEditMode()
                        } else {
                            isEditing = true
                        }
                    }
                } label: {
                    Text(isEditing ? L10n.tr("common.done", fallback: "完成") : L10n.tr("common.edit", fallback: "编辑"))
                        .font(.subheadline.weight(.semibold))
                }
                .disabled(!isEditing && currentAllIDs.isEmpty)
            }
            .alert(
                batchDeleteAlertTitle,
                isPresented: $showBatchDeleteConfirm
            ) {
                Button(
                    segment == .personal
                        ? L10n.fmt("records.batch_delete.confirm_personal", fallback: "删除 %lld 条", currentSelectedIDs.count)
                        : L10n.fmt("records.batch_delete.confirm_settlement", fallback: "删除 %lld 场", currentSelectedIDs.count),
                    role: .destructive
                ) {
                    performBatchDelete()
                }
                Button(L10n.tr("common.cancel", fallback: "取消"), role: .cancel) {}
            } message: {
                Text(batchDeleteAlertMessage)
            }
            .navigationDestination(for: RecordsRoute.self) { route in
                switch route {
                case .session(let id):
                    if let target = sessions.first(where: { $0.id == id }) {
                        SessionDetailView(
                            session: target,
                            allRecords: sessions.map(\.record),
                            onEdit: { onEditSession(target) }
                        )
                    } else {
                        EmptyStateView(
                            title: L10n.tr("session.deleted.title", fallback: "该战绩已删除"),
                            subtitle: L10n.tr("session.deleted.sub", fallback: "请返回个人战绩列表查看其他记录。")
                        )
                        .padding(16)
                        .background(AppTheme.groupedBackground)
                    }
                case .settlement(let id):
                    if let target = resolveSettlement(id: id) {
                        SettlementDetailView(
                            settlement: target,
                            sessions: sessions,
                            suggestedLocations: suggestedLocations,
                            locationLastPerHand: SettlementCreationHelper.latestPerHandByLocation(
                                from: settlements,
                                excluding: target.id
                            ),
                            lastGamePlayerCandidates: lastGamePlayerCandidates,
                            otherHistoricalPlayerCandidates: otherHistoricalPlayerCandidates,
                            onSaveAndPersist: { settlement in
                                if draftSettlementID == settlement.id {
                                    draftSettlementID = nil
                                }
                                SettlementCreationHelper.saveAndPersist(
                                    settlement,
                                    context: modelContext,
                                    isDecoyMode: appLock.isDecoyMode
                                )
                            },
                            onMarkEdited: { settlement in
                                if draftSettlementID == settlement.id {
                                    draftSettlementID = nil
                                }
                            }
                        )
                    } else {
                        EmptyStateView(
                            title: L10n.tr("settlement.deleted.title", fallback: "该对局已删除"),
                            subtitle: L10n.tr("settlement.deleted.sub", fallback: "请返回多人对局列表查看其他对局。")
                        )
                        .padding(16)
                        .background(AppTheme.groupedBackground)
                    }
                case .analytics:
                    AnalyticsView(
                        sessions: sessions,
                        onAddTap: onAddSessionTap
                    )
                }
            }
            .onChange(of: navigationPath) { oldPath, newPath in
                if backgroundDragOffset != 0 {
                    backgroundDragOffset = 0
                }
                if !newPath.isEmpty && isEditing {
                    exitEditMode()
                }
                guard let draftID = draftSettlementID else { return }
                if oldPath.contains(.settlement(draftID)) && !newPath.contains(.settlement(draftID)) {
                    discardUntouchedDraft(id: draftID)
                }
            }
            .onChange(of: currentAllIDs) { _, newIDs in
                selectedSessionIDs = selectedSessionIDs.intersection(Set(sessions.map(\.id)))
                selectedSettlementIDs = selectedSettlementIDs.intersection(Set(visibleSettlements.map(\.id)))
                if isEditing && newIDs.isEmpty {
                    withAnimation(.snappy(duration: 0.22)) {
                        exitEditMode()
                    }
                }
            }
        }
    }

    private var batchDeleteAlertTitle: String {
        let count = currentSelectedIDs.count
        return segment == .personal
            ? L10n.fmt("records.batch_delete.title_personal", fallback: "确认删除选中的 %lld 条战绩？", count)
            : L10n.fmt("records.batch_delete.title_settlement", fallback: "确认删除选中的 %lld 场多人对局？", count)
    }

    private var batchDeleteAlertMessage: String {
        segment == .personal
            ? L10n.tr("records.batch_delete.msg_personal", fallback: "删除后无法撤销，将从个人战绩和统计数据中永久移除。")
            : L10n.tr("records.batch_delete.msg_settlement", fallback: "选中对局的结算记录和本地存档文件将被删除，无法撤销。")
    }

    private var batchEditBottomBar: some View {
        let selectedCount = currentSelectedIDs.count
        return HStack(spacing: 12) {
            Button {
                AppTheme.hapticSelection()
                toggleSelectAll()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isAllSelected ? "checkmark.circle.fill" : "circle")
                        .font(.body)
                    Text(isAllSelected ? L10n.tr("common.deselect_all", fallback: "取消全选") : L10n.tr("common.select_all", fallback: "全选"))
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(isAllSelected ? Color.accentColor : .primary)
                .padding(.vertical, 6)
                .padding(.horizontal, 4)
            }
            .buttonStyle(.plain)
            .disabled(currentAllIDs.isEmpty)

            Spacer(minLength: 8)

            if selectedCount > 0 {
                Text(L10n.fmt("records.selected_count", fallback: "已选 %lld 项", selectedCount))
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Button {
                AppTheme.hapticMediumImpact()
                showBatchDeleteConfirm = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "trash")
                        .font(.subheadline.weight(.semibold))
                    Text(selectedCount > 0
                         ? L10n.fmt("common.delete_count", fallback: "删除 (%lld)", selectedCount)
                         : L10n.tr("common.delete", fallback: "删除"))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(
                    Capsule(style: .continuous)
                        .fill(selectedCount > 0 ? Color.red : Color.secondary.opacity(0.35))
                )
            }
            .buttonStyle(.plain)
            .disabled(selectedCount == 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.12), radius: 12, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    private func toggleSelectAll() {
        switch segment {
        case .personal:
            if isAllSelected {
                selectedSessionIDs.removeAll()
            } else {
                selectedSessionIDs = currentAllIDs
            }
        case .settlement:
            if isAllSelected {
                selectedSettlementIDs.removeAll()
            } else {
                selectedSettlementIDs = currentAllIDs
            }
        }
    }

    private func exitEditMode() {
        isEditing = false
        selectedSessionIDs.removeAll()
        selectedSettlementIDs.removeAll()
    }

    private func performBatchDelete() {
        switch segment {
        case .personal:
            let idsToDelete = selectedSessionIDs
            let targets = sessions.filter { idsToDelete.contains($0.id) }
            for session in targets {
                modelContext.delete(session)
            }
            try? modelContext.save()
        case .settlement:
            let idsToDelete = selectedSettlementIDs
            let targets = visibleSettlements.filter { idsToDelete.contains($0.id) }
            for settlement in targets {
                deleteSettlement(settlement)
            }
        }

        withAnimation(.snappy(duration: 0.22)) {
            exitEditMode()
        }
    }

    private func discardUntouchedDraft(id: UUID) {
        draftSettlementID = nil
        if let target = resolveSettlement(id: id) {
            if pendingSettlement?.id == id {
                pendingSettlement = nil
            }
            SettlementCreationHelper.deleteSettlement(
                target,
                context: modelContext,
                isDecoyMode: appLock.isDecoyMode
            )
        }
    }

    private func resolveSettlement(id: UUID) -> GameSettlement? {
        if let found = settlements.first(where: { $0.id == id }) {
            return found
        }
        if let pending = pendingSettlement, pending.id == id {
            return pending
        }
        return nil
    }

    private func duplicateSettlement(_ source: GameSettlement) {
        let candidates = source.sortedPlayers.map {
            SelectablePlayerCandidate(name: $0.name, isMe: $0.isMe)
        }
        let perHand = source.defaultBuyIn > 0 ? source.defaultBuyIn : 200
        let created = SettlementCreationHelper.createSettlement(
            date: Date(),
            location: source.location,
            defaultBuyIn: perHand,
            durationHours: source.durationHours,
            initialPlayers: candidates,
            context: modelContext,
            isDecoyMode: appLock.isDecoyMode
        )
        pendingSettlement = created
        navigationPath = [.settlement(created.id)]
    }

    private func deleteSettlement(_ settlement: GameSettlement) {
        let deletedID = settlement.id
        if draftSettlementID == deletedID {
            draftSettlementID = nil
        }
        navigationPath.removeAll { $0 == .settlement(deletedID) }
        if pendingSettlement?.id == deletedID {
            pendingSettlement = nil
        }
        SettlementCreationHelper.deleteSettlement(
            settlement,
            context: modelContext,
            isDecoyMode: appLock.isDecoyMode
        )
    }
}

/// Installs a horizontal pan gesture recognizer that ONLY triggers when the touch
/// starts on the background (outside any `UICollectionViewCell` / `UITableViewCell`),
/// leaving swipes that start on list cells 100% free for native `.swipeActions`.
private struct BackgroundSegmentSwipeInstaller: UIViewRepresentable {
    let canSwipeLeft: Bool
    let canSwipeRight: Bool
    let isEnabled: Bool
    let onDragChanged: (CGFloat) -> Void
    let onDragEnded: (CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.onWindowAttached = { [weak coordinator = context.coordinator] anchor in
            coordinator?.attachIfNeeded(to: anchor)
        }
        return view
    }

    func updateUIView(_ uiView: AnchorView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.attachIfNeeded(to: uiView)
        context.coordinator.syncEnabledState()
    }

    static func dismantleUIView(_ uiView: AnchorView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class AnchorView: UIView {
        var onWindowAttached: ((AnchorView) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                onWindowAttached?(self)
            }
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: BackgroundSegmentSwipeInstaller
        private weak var anchorView: UIView?
        private weak var hostView: UIView?
        private var panGesture: UIPanGestureRecognizer?

        init(parent: BackgroundSegmentSwipeInstaller) {
            self.parent = parent
        }

        func attachIfNeeded(to anchor: UIView) {
            anchorView = anchor
            guard let targetHost = Self.enclosingControllerView(for: anchor) else { return }
            if hostView === targetHost, let pan = panGesture {
                pan.isEnabled = parent.isEnabled
                return
            }
            detach()

            let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            pan.delegate = self
            pan.cancelsTouchesInView = false
            pan.isEnabled = parent.isEnabled
            targetHost.addGestureRecognizer(pan)
            hostView = targetHost
            panGesture = pan
        }

        func syncEnabledState() {
            panGesture?.isEnabled = parent.isEnabled
        }

        private static func enclosingControllerView(for view: UIView) -> UIView? {
            var responder: UIResponder? = view.next
            while let current = responder {
                if let vc = current as? UIViewController {
                    return vc.view
                }
                responder = current.next
            }
            return view.superview
        }

        func detach() {
            if let pan = panGesture, let host = hostView {
                host.removeGestureRecognizer(pan)
            }
            panGesture = nil
            hostView = nil
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard parent.isEnabled,
                  let pan = gestureRecognizer as? UIPanGestureRecognizer,
                  pan.numberOfTouches == 1,
                  let host = hostView,
                  let anchor = anchorView,
                  anchor.window != nil,
                  !anchor.isHidden,
                  host.window?.rootViewController?.presentedViewController == nil else {
                return false
            }

            let pointInAnchor = pan.location(in: anchor)
            guard anchor.bounds.contains(pointInAnchor) else { return false }

            let pointInHost = pan.location(in: host)
            // Keep the leading edge free for NavigationStack interactive pop gestures.
            guard pointInHost.x >= 24 else { return false }

            let velocity = pan.velocity(in: host)
            guard abs(velocity.x) > abs(velocity.y) * 1.25 else { return false }

            if velocity.x < 0 && !parent.canSwipeLeft { return false }
            if velocity.x > 0 && !parent.canSwipeRight { return false }

            if let hitView = host.hitTest(pointInHost, with: nil),
               Self.isInsideListCell(hitView) {
                return false
            }

            return true
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            false
        }

        @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
            guard let host = hostView else { return }
            let translationX = pan.translation(in: host).x
            let velocityX = pan.velocity(in: host).x

            switch pan.state {
            case .began, .changed:
                let clamped: CGFloat
                if !parent.canSwipeLeft && translationX < 0 {
                    clamped = 0
                } else if !parent.canSwipeRight && translationX > 0 {
                    clamped = 0
                } else {
                    clamped = translationX
                }
                parent.onDragChanged(clamped)
            case .ended, .cancelled, .failed:
                parent.onDragEnded(translationX, velocityX)
            default:
                break
            }
        }

        private static func isInsideListCell(_ view: UIView) -> Bool {
            var current: UIView? = view
            while let node = current {
                if node is UICollectionViewCell || node is UITableViewCell {
                    return true
                }
                current = node.superview
            }
            return false
        }
    }
}
