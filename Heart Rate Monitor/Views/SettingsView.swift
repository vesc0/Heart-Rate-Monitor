import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system:
            return nil
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }
}

struct SettingsView: View {
    @ObservedObject var vm: HeartRateViewModel
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("appTheme") private var appThemeRawValue: String = AppTheme.system.rawValue
    @AppStorage("enableTapMeasurement") private var enableTapMeasurement = false
    @State private var isExportingHistory = false
    @State private var healthExportMessage = ""
    @State private var showHealthExportAlert = false
    @State private var showExportConfirmAlert = false

    private var selectedTheme: Binding<AppTheme> {
        Binding(
            get: { AppTheme(rawValue: appThemeRawValue) ?? .system },
            set: { appThemeRawValue = $0.rawValue }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    AccentPillPicker(
                        options: AppTheme.allCases,
                        selection: selectedTheme,
                        title: \.rawValue
                    )
                    .padding(.vertical, 2)
                }
                .listRowBackground(AppPalette.listRowSurface(for: colorScheme))

                Section {
                    Toggle("Enable Tap Measurement", isOn: $enableTapMeasurement)
                        .tint(.red)
                } header: {
                    Text("Measurement")
                } footer: {
                    Text("When enabled, you can switch to manual tap measurement on the Measure screen.")
                }
                .listRowBackground(AppPalette.listRowSurface(for: colorScheme))

                Section("Apple Health") {
                    Toggle(isOn: Binding(
                        get: { vm.isAppleHealthSyncEnabled },
                        set: { vm.setAppleHealthSyncEnabled($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Save New Measurements")
                            Text("Write each new BPM result to Apple Health.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(.red)

                    Button {
                        if vm.log.isEmpty {
                            exportHistoryToAppleHealth()
                        } else {
                            showExportConfirmAlert = true
                        }
                    } label: {
                        HStack(spacing: 10) {
                            if isExportingHistory {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.red)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text("Sync Past History")
                                    .foregroundStyle(.primary)
                                Text("Export your existing records to Apple Health.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if !isExportingHistory {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isExportingHistory)
                }
                .listRowBackground(AppPalette.listRowSurface(for: colorScheme))

                Section {
                    NavigationLink("How Heart Rate Monitor works") {
                        howItWorks
                    }
                    NavigationLink("About") {
                        aboutView
                    }
                }
                .listRowBackground(AppPalette.listRowSurface(for: colorScheme))
            }
            .scrollContentBackground(.hidden)
            .background(AppAmbientBackground())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
            .alert("Export History?", isPresented: $showExportConfirmAlert) {
                Button("No", role: .cancel) {}
                Button("Yes") {
                    exportHistoryToAppleHealth()
                }
            } message: {
                Text("This will export \(vm.log.count) records to Apple Health. Are you sure?")
            }
            .alert("Apple Health Sync", isPresented: $showHealthExportAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(healthExportMessage)
            }
        }
    }

    private var howItWorks: some View {
        List {
            Section("Measuring heart rate") {
                iconExplanation(
                    symbol: "camera.fill",
                    tint: .red,
                    title: "Camera measurement (PPG)",
                    text: "The rear flash shines light into your fingertip while the camera watches tiny brightness changes with each pulse wave. Every heartbeat briefly increases blood volume in your finger, which absorbs slightly more light. The app detects each beat's timing and starts a 12-second countdown once your pulse locks in."
                )
                bulletListRow(
                    symbol: "checkmark.circle.fill",
                    tint: .green,
                    title: "Tips for accurate readings",
                    items: [
                        "Cover the rear camera lens and flash gently with your fingertip.",
                        "Hold still and avoid pressing too hard, which can restrict blood flow.",
                        "Warm hands and steady breathing help the sensor lock on faster."
                    ]
                )
                iconExplanation(
                    symbol: "hand.tap.fill",
                    tint: .red,
                    title: "Tap measurement",
                    text: "Optional manual mode (enable in Settings). Feel your pulse on your neck or wrist and tap the heart on every beat. The app measures the intervals between your taps over 12 seconds for heart rate (or 60 seconds for stress)."
                )
            }

            Section("Heart rate zones") {
                zoneRow(color: .green, label: "Normal", range: "60–100 BPM", detail: "Typical resting range for most adults.")
                zoneRow(color: .yellow, label: "Borderline", range: "50–59 or 101–110 BPM", detail: "Slightly below or above typical resting range.")
                zoneRow(color: .red, label: "Out of range", range: "< 50 or > 110 BPM", detail: "Common during exercise or deep rest; check your activity state.")
            }

            Section("Stress estimation") {
                iconExplanation(
                    symbol: "brain.head.profile",
                    tint: .purple,
                    title: "On-device HRV analysis",
                    text: "A 60-second session measures beat-to-beat timing (heart rate variability) and estimates stress locally on your iPhone."
                )

                zoneRow(color: .green, label: "Low", range: "0–39%", detail: "Calm, steady rhythm — a good recovery baseline.")
                zoneRow(color: .orange, label: "Moderate", range: "40–69%", detail: "Mild strain or alertness from busy periods, caffeine, or light activity.")
                zoneRow(color: .red, label: "High", range: "70–100%", detail: "Elevated tension or load — try a few slow breaths or rest.")

                iconExplanation(
                    symbol: "chart.bar.xaxis",
                    tint: AppPalette.accentRed,
                    title: "Insights & SHAP details",
                    text: "Tap any saved stress measurement for a plain-language summary, optional Apple Intelligence note, and expandable SHAP breakdown."
                )
            }

            Section("Reading your stats") {
                bulletListRow(
                    symbol: "chart.bar.fill",
                    tint: AppPalette.accentRed,
                    title: "Monthly charts",
                    items: [
                        "Each bar shows your daily min-to-max range, shaded deeper the further it moves from the normal zone.",
                        "The white dot marks your daily average; the dashed line shows your monthly average.",
                        "Swipe left or right on the chart to move between months.",
                        "Tap any day to filter the measurement list below."
                    ]
                )
                iconExplanation(
                    symbol: "figure.run",
                    tint: .orange,
                    title: "Activity states",
                    text: "Tagging readings as Resting, Activity, or Recovery compares your BPM against expected ranges for what you were doing."
                )
            }

            Section("Apple Health") {
                iconExplanation(
                    symbol: "heart.text.square.fill",
                    tint: .red,
                    title: "Automatic sync",
                    text: "Turn on Save New Measurements in Settings to automatically write each new heart rate reading (BPM and timestamp) to Apple Health."
                )
                iconExplanation(
                    symbol: "arrow.triangle.2.circlepath",
                    tint: .red,
                    title: "Sync past history",
                    text: "Use Sync Past History in Settings to export your existing heart rate records to Apple Health at any time."
                )
                bulletListRow(
                    symbol: "hand.raised.fill",
                    tint: .pink,
                    title: "What is shared",
                    items: [
                        "Only BPM values and timestamps are written to Apple Health.",
                        "Stress estimates, SHAP details, and activity states stay privately inside this app.",
                        "You can manage or revoke permissions anytime in iPhone Settings → Health."
                    ]
                )
            }

            Section("Privacy & wellness") {
                bulletListRow(
                    symbol: "lock.shield.fill",
                    tint: .blue,
                    title: "Your data stays private",
                    items: [
                        "All pulse readings, stress modeling, and history stay on your iPhone with no account required.",
                        "Apple Health sync is optional and only writes BPM and timestamps when enabled.",
                        "For educational and fitness wellness tracking only — not a medical device."
                    ]
                )
            }
        }
        .navigationTitle("How it works")
        .scrollContentBackground(.hidden)
        .background(AppAmbientBackground())
    }

    private func iconExplanation(symbol: String, tint: Color, title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.headline)
            }
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .listRowBackground(AppPalette.listRowSurface(for: colorScheme))
    }

    private func zoneRow(color: Color, label: String, range: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Circle()
                    .fill(color)
                    .frame(width: 9, height: 9)
                Text(label)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(range)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(color.opacity(0.14), in: Capsule())
            }
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .listRowBackground(AppPalette.listRowSurface(for: colorScheme))
    }

    private func bulletListRow(symbol: String, tint: Color, title: String, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.headline)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .top, spacing: 8) {
                        Circle()
                            .fill(AppPalette.accentRed.opacity(0.75))
                            .frame(width: 5, height: 5)
                            .padding(.top, 7)
                        Text(item)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.vertical, 2)
        .listRowBackground(AppPalette.listRowSurface(for: colorScheme))
    }

    private var aboutView: some View {
        List {
            LabeledContent("Version", value: bundleValue("CFBundleShortVersionString"))
                .listRowBackground(AppPalette.listRowSurface(for: colorScheme))
            LabeledContent("Build", value: bundleValue("CFBundleVersion"))
                .listRowBackground(AppPalette.listRowSurface(for: colorScheme))
            explanation(
                "On-device design",
                "Heart rate detection, heart rate variability features, and stress estimation run completely on your iPhone with no server or account required."
            )
            Link(
                "Send feedback on GitHub",
                destination: URL(string: "https://github.com/vesc0/Heart-Rate-Monitor/issues")!
            )
            .listRowBackground(AppPalette.listRowSurface(for: colorScheme))
        }
        .navigationTitle("About")
        .scrollContentBackground(.hidden)
        .background(AppAmbientBackground())
    }

    private func explanation(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
            Text(text)
                .foregroundStyle(.secondary)
        }
        .listRowBackground(AppPalette.listRowSurface(for: colorScheme))
    }

    private func bundleValue(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "—"
    }

    private func exportHistoryToAppleHealth() {
        guard !isExportingHistory else { return }
        isExportingHistory = true

        Task {
            let result = await vm.exportHistoryToAppleHealth()
            let message: String

            if result.totalCount == 0 {
                message = "No measurements found to export."
            } else if result.exportedCount == result.totalCount {
                message = "Export completed. Synced \(result.exportedCount) measurements to Apple Health."
            } else if result.exportedCount == 0 {
                message = "Export could not be completed. Please allow Apple Health access and try again."
            } else {
                message = "Partial export: \(result.exportedCount) synced, \(result.failedCount) failed."
            }

            await MainActor.run {
                healthExportMessage = message
                showHealthExportAlert = true
                isExportingHistory = false
            }
        }
    }
}
