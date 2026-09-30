import SwiftUI

extension View {
    /// `sensoryFeedback` that stays silent when the reader turns Haptics off in
    /// Settings. Use this for every haptic in the app, so one switch covers them all.
    func hapticFeedback<T: Equatable>(
        _ feedback: SensoryFeedback,
        trigger: T,
        condition: @escaping (_ old: T, _ new: T) -> Bool = { _, _ in true }
    ) -> some View {
        modifier(HapticFeedback(feedback: feedback, trigger: trigger, condition: condition))
    }
}

private struct HapticFeedback<T: Equatable>: ViewModifier {
    @AppStorage(SettingsKey.haptics) private var haptics = true
    let feedback: SensoryFeedback
    let trigger: T
    let condition: (T, T) -> Bool

    func body(content: Content) -> some View {
        // Returning nil plays nothing; the setting is read at the moment it fires.
        content.sensoryFeedback(trigger: trigger) { old, new in
            haptics && condition(old, new) ? feedback : nil
        }
    }
}
