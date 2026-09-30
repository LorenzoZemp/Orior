import SwiftData
import SwiftUI

/// The reader's preferences, library housekeeping and credits. A native `Form`,
/// its groups tinted with the `glass` colour over the frozen backdrop.
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var recents: [RecentWord]

    @AppStorage(SettingsKey.liftAutomatically) private var liftAutomatically = true
    @AppStorage(SettingsKey.haptics) private var haptics = true
    @AppStorage(SettingsKey.floatingConstellation) private var floatingConstellation = true
    @AppStorage(SettingsKey.appearance) private var appearance = Appearance.system

    @State private var confirmingClear = false

    var body: some View {
        Form {
            Section {
                Toggle("Lift words automatically", isOn: $liftAutomatically)
                Toggle("Haptics", isOn: $haptics)
                Toggle("Floating constellation", isOn: $floatingConstellation)
            } header: {
                header("Reading")
            }
            .tint(.verdigris)
            .listRowBackground(Color.glass)

            Section {
                Picker("Appearance", selection: $appearance) {
                    ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            } header: {
                header("Appearance")
            }
            .listRowBackground(Color.glass)

            Section {
                // The screen's one rubric element; muted when there's nothing to clear.
                Button("Clear recent searches") { confirmingClear = true }
                    .foregroundStyle(recents.isEmpty ? Color.inkMuted : Color.rubric)
                    .disabled(recents.isEmpty)
                    // Asks first: the list being cleared isn't visible from here.
                    .confirmationDialog("Clear recent searches?", isPresented: $confirmingClear, titleVisibility: .visible) {
                        Button("Clear", role: .destructive) {
                            RecentWord.clearAll(in: modelContext)
                        }
                    }
            } header: {
                header("Library")
            }
            .listRowBackground(Color.glass)

            Section {
                NavigationLink("Sources and credits", value: Route.sources)
                linkRow("Rate Orior", destination: AppLinks.reviewURL)
                linkRow("Send feedback", destination: AppLinks.feedbackURL)
            } header: {
                header("About")
            } footer: {
                footer
            }
            .listRowBackground(Color.glass)
        }
        .foregroundStyle(.ink)
        .environment(\.defaultMinListRowHeight, 52)
        .scrollContentBackground(.hidden)
        .background { Backdrop() }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Settings")
                    .oriorText(.nodeForm)
                    .foregroundStyle(.ink)
            }
        }
    }

    private func header(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .oriorText(.label)
            .foregroundStyle(.inkMuted)
    }

    /// A row that leaves the app (App Store, Mail), with the same chevron as a
    /// pushed row so the list reads evenly.
    private func linkRow(_ title: LocalizedStringKey, destination: URL) -> some View {
        Link(destination: destination) {
            HStack {
                Text(title)
                    .foregroundStyle(.ink)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 2) {
            Text("Orior \(AppLinks.version) · Made with Love in Melbourne")
            Text("Camera images never leave your iPhone.")
        }
        .oriorText(.caption)
        .foregroundStyle(.inkMuted)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, Space.s6)
    }
}
