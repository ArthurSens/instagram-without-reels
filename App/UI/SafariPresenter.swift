import FocusCore
import SafariServices
import SwiftUI
import UIKit

/// A visible SwiftUI home screen presents Safari with its standard modal style.
@MainActor
struct SafariPresenter: UIViewControllerRepresentable {
    let launcher: SafariLauncher

    func makeUIViewController(context: Context) -> UIViewController {
        ShortcutHost(rootView: ShortcutsView(launcher: launcher))
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        // Keep the existing presenter and any open conversation across scene changes.
    }
}

@MainActor
private final class ShortcutHost: UIHostingController<ShortcutsView> {
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        rootView.launcher.appeared(in: self)
    }
}

@MainActor
final class SafariLauncher: ObservableObject {
    @Published private(set) var filter = FilterStatus.checking
    @Published private(set) var shortcutsReady = false
    @Published var presentationFailed = false
    @Published var settingsFailed = false
    private var blockerID: String? { Bundle.main.bundleIdentifier.map { $0 + ".Reels" } }

    #if compiler(>=6.2.3)
    @available(iOS 26.2, *)
    func showExtensionSettings() {
        guard active, let id = blockerID else { settingsFailed = true; return }
        SFSafariSettings.openExtensionsSettings(forIdentifiers: [id]) { [weak self] error in
            self?.settingsFailed = error != nil
        }
    }
    #endif

    private weak var host: UIViewController?
    private var active = false
    private var launch = SafariLaunch()
    private var filterCheck: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var rulesUpdate: Task<Bool, Never>?

    func appeared(in host: UIViewController) {
        self.host = host
        openInitialDestinationIfReady()
    }

    func sceneChanged(to phase: ScenePhase) {
        active = phase == .active
        guard active else { return }
        refreshFilter()
    }

    // Either event can arrive first. Dismissal and foregrounding must never
    // trigger a second automatic presentation.
    private func openInitialDestinationIfReady() {
        guard active, host != nil, filter != .checking, filter != .updating else { return }
        guard filter.canOpenSafari else {
            shortcutsReady = true
            return
        }
        guard let destination = launch.takeInitialDestination(when: filter) else { return }
        open(destination, animated: false)
    }

    func open(_ destination: SafariDestination, animated: Bool = true) {
        guard filter.canOpenSafari else { return }
        guard active, let host, host.viewIfLoaded?.window != nil,
              !host.isBeingDismissed, host.presentedViewController == nil else {
            if !shortcutsReady {
                shortcutsReady = true
                presentationFailed = true
            }
            return
        }
        let safari = SFSafariViewController(url: destination.url)
        safari.dismissButtonStyle = .done
        host.present(safari, animated: animated) { [weak self] in
            // Only reveal the shortcuts once Safari covers the launch surface.
            self?.shortcutsReady = true
        }
    }

    func refreshFilter() {
        filterCheck?.cancel()
        timeout?.cancel()
        filter = .checking

        // Offer a retry after four seconds and ignore a late result.
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            filterCheck?.cancel()
            finish(filter == .updating ? .updateFailed : .unknown)
        }
        filterCheck = Task { [weak self] in
            guard let self else { return }
            let result = await checkFilter()
            guard !Task.isCancelled else { return }
            timeout?.cancel()
            finish(result)
        }
    }

    private func finish(_ status: FilterStatus) {
        if status == .disabled || status == .updateFailed {
            rulesUpdate?.cancel()
            rulesUpdate = nil
        }
        filter = status
        openInitialDestinationIfReady()
    }

    private func checkFilter() async -> FilterStatus {
        guard let identifier = blockerID else { return .unknown }
        do {
            let state = try await SFContentBlockerManager.stateOfContentBlocker(withIdentifier: identifier)
            guard !Task.isCancelled else { return .unknown }
            guard state.isEnabled else { return .disabled }
        } catch {
            return .unknown
        }

        // Reuse a successful or in-flight update, even after a trip to Settings.
        // Nothing about the session or extension is persisted by the app.
        filter = .updating
        if rulesUpdate == nil {
            rulesUpdate = Task {
                do {
                    try await SFContentBlockerManager.reloadContentBlocker(withIdentifier: identifier)
                    return true
                } catch {
                    return false
                }
            }
        }
        let updated = await rulesUpdate?.value
        return updated == true ? .enabled : .updateFailed
    }
}
