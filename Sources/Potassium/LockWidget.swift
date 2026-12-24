import SwiftUI

/// The extensions that can also sit on the locked screen.
@MainActor enum LockWidget: String, CaseIterable {
    case weather, batteries, next, claude, system

    private var ext: Ext? { switch self { case .weather: .weather; case .batteries: .batteries; case .claude: .claude; case .next, .system: nil } }

    var on: Bool {
        let p = Store.shared.prefs
        return p.lockScreen && p.lockWidgets && p.widgets.contains(rawValue) && ext?.on != false && (self != .next || p.notchCalendar)
    }

    /// Turning one on also adds the extension it reads from, and anything that would have kept it hidden.
    func set(_ v: Bool) {
        if v, let ext, !ext.on { ext.set(true) }
        Store.shared.change { p in
            // the others were hidden, so they don't all come back with this one
            if v, !(p.lockScreen && p.lockWidgets) { p.widgets = [] }
            p.widgets.removeAll { $0 == rawValue }
            guard v else { return }
            p.widgets.append(rawValue)
            p.lockScreen = true
            p.lockWidgets = true
            if self == .next { p.notchCalendar = true }
        }
        if v, self == .next, Agenda.shared.access != .fullAccess { Agenda.shared.ask() }
    }
}

/// Sits on an extension's card.
struct LockChip: View {
    let widget: LockWidget, name: String
    var body: some View {
        let on = widget.on
        Button { withAnimation(Motion.snap) { widget.set(!on) }; Feedback.tap() } label: {
            HStack(spacing: 5) { Icon(on ? .tick : .lock, 11); Text("lock screen") }
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(on ? Theme.text : Theme.dim)
                .padding(.leading, 7).padding(.trailing, 9).frame(height: 22).background(Theme.over(on ? 0.16 : 0.07), in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain).help(on ? "take it off the lock screen" : "show it on the lock screen").accessibilityLabel("\(name) on the lock screen").accessibilityAddTraits(on ? .isSelected : [])
    }
}
