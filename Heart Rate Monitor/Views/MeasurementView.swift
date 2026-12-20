import SwiftUI
import UIKit

enum MeasurementCategory: String, CaseIterable, Identifiable {
    case heartRate = "Heart Rate"
    case stress = "Stress"
    var id: String { rawValue }
}

enum MeasurementInputMode: String, CaseIterable, Identifiable {
    case camera = "Camera"
    case tap = "Tap"
    var id: String { rawValue }
}

struct MeasurementView: View {
    @ObservedObject var vm: HeartRateViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("enableTapMeasurement") private var enableTapMeasurement = false
    @State private var category: MeasurementCategory = .heartRate
    @State private var heartRateMode: MeasurementInputMode = .camera
    @State private var stressMode: MeasurementInputMode = .camera
    @StateObject private var autoVM = AutoHeartRateViewModel()
    @StateObject private var stressVM = StressViewModel()
    @StateObject private var tapStressVM = TapStressViewModel()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                AccentPillPicker(
                    options: MeasurementCategory.allCases,
                    selection: $category,
                    title: \.rawValue
                )
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 4)

                // Measurement content
                Group {
                    switch category {
                    case .heartRate:
                        if enableTapMeasurement {
                            TabView(selection: $heartRateMode) {
                                CameraContentView(vm: vm, autoVM: autoVM) {
                                    stopTapHeartRateIfNeeded()
                                }
                                .tag(MeasurementInputMode.camera)

                                TapContentView(vm: vm) {
                                    stopCameraHeartRateIfNeeded()
                                }
                                .tag(MeasurementInputMode.tap)
                            }
                            .tabViewStyle(.page(indexDisplayMode: .always))
                            .indexViewStyle(.page(backgroundDisplayMode: .always))
                            .onAppear {
                                applyPageIndicatorColors()
                            }
                            .onChange(of: colorScheme) { _, _ in
                                applyPageIndicatorColors()
                            }
                            .onChange(of: heartRateMode) { _, newMode in
                                switch newMode {
                                case .tap:
                                    stopCameraHeartRateIfNeeded()
                                case .camera:
                                    stopTapHeartRateIfNeeded()
                                }
                            }
                        } else {
                            CameraContentView(vm: vm, autoVM: autoVM) {
                                stopTapHeartRateIfNeeded()
                            }
                        }
                    case .stress:
                        if enableTapMeasurement {
                            TabView(selection: $stressMode) {
                                StressContentView(vm: vm, stressVM: stressVM) {
                                    stopHeartRateMeasurementsIfNeeded()
                                    stopTapStressIfNeeded()
                                }
                                .tag(MeasurementInputMode.camera)

                                TapStressContentView(vm: vm, tapStressVM: tapStressVM) {
                                    stopHeartRateMeasurementsIfNeeded()
                                    stopCameraStressIfNeeded()
                                }
                                .tag(MeasurementInputMode.tap)
                            }
                            .tabViewStyle(.page(indexDisplayMode: .always))
                            .indexViewStyle(.page(backgroundDisplayMode: .always))
                            .onAppear {
                                applyPageIndicatorColors()
                            }
                            .onChange(of: colorScheme) { _, _ in
                                applyPageIndicatorColors()
                            }
                            .onChange(of: stressMode) { _, newMode in
                                switch newMode {
                                case .tap:
                                    stopCameraStressIfNeeded()
                                case .camera:
                                    stopTapStressIfNeeded()
                                }
                            }
                        } else {
                            StressContentView(vm: vm, stressVM: stressVM) {
                                stopHeartRateMeasurementsIfNeeded()
                                stopTapStressIfNeeded()
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .background(AppAmbientBackground())
            .navigationTitle("Measure")
            .navigationBarTitleDisplayMode(.large)
            .onChange(of: enableTapMeasurement) { _, enabled in
                if !enabled {
                    stopTapHeartRateIfNeeded()
                    stopTapStressIfNeeded()
                    heartRateMode = .camera
                    stressMode = .camera
                }
            }
            .onChange(of: category) { _, newCategory in
                switch newCategory {
                case .heartRate:
                    stopStressMeasurementsIfNeeded()
                case .stress:
                    stopHeartRateMeasurementsIfNeeded()
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase != .active {
                    stopAllMeasurementsIfNeeded()
                }
            }
            .onDisappear {
                stopAllMeasurementsIfNeeded()
            }
        }
    }

    private func applyPageIndicatorColors() {
        if colorScheme == .light {
            UIPageControl.appearance().currentPageIndicatorTintColor = .systemRed
            UIPageControl.appearance().pageIndicatorTintColor = UIColor.systemGray3.withAlphaComponent(0.65)
        } else {
            UIPageControl.appearance().currentPageIndicatorTintColor = .systemRed
            UIPageControl.appearance().pageIndicatorTintColor = UIColor.white.withAlphaComponent(0.35)
        }
    }

    private func stopTapHeartRateIfNeeded() {
        if vm.phase == .measuring {
            vm.stopSession()
        }
    }

    private func stopCameraHeartRateIfNeeded() {
        if autoVM.phase == .measuring {
            autoVM.stopSessionEarly()
        }
    }

    private func stopCameraStressIfNeeded() {
        if stressVM.phase == .measuring {
            stressVM.stopSessionEarly()
        }
    }

    private func stopTapStressIfNeeded() {
        if tapStressVM.phase == .measuring {
            tapStressVM.stopSession()
        }
    }

    private func stopHeartRateMeasurementsIfNeeded() {
        stopTapHeartRateIfNeeded()
        stopCameraHeartRateIfNeeded()
    }

    private func stopStressMeasurementsIfNeeded() {
        stopCameraStressIfNeeded()
        stopTapStressIfNeeded()
    }

    private func stopAllMeasurementsIfNeeded() {
        stopHeartRateMeasurementsIfNeeded()
        stopStressMeasurementsIfNeeded()
    }
}

// MARK: - Stress Measurement Content (Camera)

private struct StressContentView: View {
    @ObservedObject var vm: HeartRateViewModel
    @ObservedObject var stressVM: StressViewModel
    @AppStorage("enableTapMeasurement") private var enableTapMeasurement = false
    @State private var selectedState: MeasurementState? = nil
    let onStart: () -> Void

    private var totalForCurrentPhase: Int {
        switch stressVM.phase {
        case .measuring: return 60
        default: return 0
        }
    }

    var body: some View {
        ZStack {
            VStack(spacing: 16) {
                if stressVM.phase == .idle {
                    VStack(spacing: 16) {
                        Image(systemName: "brain.head.profile")
                            .font(.system(size: 48))
                            .foregroundStyle(.red.opacity(0.85))
                            .padding(.bottom, 4)

                        Text("Stress Measurement")
                            .font(.title2)
                            .fontWeight(.bold)

                        Text("Place your fingertip over the camera and keep it still for 60 seconds. The app estimates stress from changes in your pulse, right on this device.")
                            .multilineTextAlignment(.center)
                            .foregroundColor(.secondary)
                            .padding(.horizontal)

                        Button {
                            onStart()
                            stressVM.startSession()
                        } label: {
                            Label("Start Stress Session", systemImage: "play.fill")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.red)
                        .padding(.horizontal, 56)
                        .padding(.top, 8)
                    }
                    .frame(maxHeight: .infinity, alignment: .center)

                } else if stressVM.phase == .measuring {
                    VStack(spacing: 16) {
                        Spacer()

                        ZStack {
                            CameraPreview(session: stressVM.session)
                                .frame(width: 180, height: 180)
                                .clipShape(Circle())

                            HeartTimerView(
                                heartScale: stressVM.heartScale,
                                secondsLeft: stressVM.secondsLeft,
                                totalSeconds: totalForCurrentPhase,
                                heartSize: 126,
                                color: .purple,
                                showHeart: stressVM.secondsLeft > 0,
                                heartIconScale: 0.78
                            )
                        }

                        Group {
                            if let error = stressVM.errorMessage {
                                Text(error)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal)
                            } else if stressVM.canShowBPM, let bpm = stressVM.currentBPM {
                                Text("\(bpm) BPM")
                                    .font(.system(size: 42, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                            } else {
                                Text("Calibrating… keep fingertip on camera")
                                    .foregroundColor(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 68, alignment: .top)

                        Spacer()
                    }

                } else if stressVM.phase == .finished {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 20) {
                                if let bpm = stressVM.currentBPM {
                                    HStack(spacing: 6) {
                                        Image(systemName: "heart.fill")
                                            .foregroundStyle(.red)
                                        Text("\(bpm) BPM")
                                            .font(.title3.weight(.semibold))
                                            .monospacedDigit()
                                    }
                                    .foregroundStyle(.secondary)
                                }

                                if stressVM.isPredicting {
                                    ProgressView("Analyzing on this device…")
                                } else if let result = stressVM.stressResult {
                                    VStack(spacing: 4) {
                                        Text(result.percentage / 100, format: .percent.precision(.fractionLength(0...1)))
                                            .font(.system(size: 48, weight: .bold, design: .rounded))
                                            .foregroundStyle(result.band.color)
                                            .accessibilityAddTraits(.isHeader)

                                        Text("\(result.band.rawValue) estimated stress")
                                            .font(.title3.weight(.semibold))
                                    }

                                    StressExplanationView(
                                        estimate: result,
                                        explanation: stressVM.explanation,
                                        onSHAPExpanded: {
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                                withAnimation(.easeInOut(duration: 0.3)) {
                                                    proxy.scrollTo("shapDetailsBottom", anchor: .bottom)
                                                }
                                            }
                                        }
                                    )
                                    .padding(16)
                                    .glassCard(cornerRadius: 16)

                                    if stressVM.isWritingExplanation {
                                        ProgressView("Writing an Apple Intelligence explanation…")
                                            .font(.footnote)
                                    }
                                } else if let predictionError = stressVM.errorMessage {
                                    Text(predictionError)
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.center)
                                }

                                if let bpm = stressVM.currentBPM {
                                    MeasurementStatePromptCard(bpm: bpm, selectedState: $selectedState)

                                    Button(action: saveFinishedStressMeasurement) {
                                        Label(
                                            stressVM.stressResult == nil && !stressVM.isPredicting
                                                ? "Save Heart Rate" : "Save Measurement",
                                            systemImage: "checkmark"
                                        )
                                        .fontWeight(.semibold)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                    }
                                    .buttonStyle(.glassProminent)
                                    .tint(.red)
                                    .disabled(selectedState == nil || stressVM.isPredicting)
                                }

                                Button("Measure Again", action: stressVM.dismissResult)
                            }
                            .padding(.horizontal, 24)
                            .padding(.vertical, 24)
                            .frame(maxWidth: .infinity, minHeight: 400)
                        }
                    }
                }

                Spacer()

                Group {
                    if stressVM.phase == .measuring {
                        LiquidGlassStopButton {
                            stressVM.stopSessionEarly()
                        }
                    }
                }
                .padding(.bottom, enableTapMeasurement ? 44 : 24)
            }
        }
        .onChange(of: stressVM.phase) { _, newPhase in
            if newPhase != .finished {
                selectedState = nil
            }
        }
        .alert("Flash Unavailable", isPresented: .constant(stressVM.flashUnavailableAlert != nil)) {
            Button("OK") {
                stressVM.flashUnavailableAlert = nil
                stressVM.stopSessionEarly()
            }
        } message: {
            if let alert = stressVM.flashUnavailableAlert {
                Text(alert)
            }
        }
    }

    private func saveFinishedStressMeasurement() {
        guard let bpm = stressVM.currentBPM, let state = selectedState else { return }
        let entry = HeartRateEntry(
            bpm: bpm,
            date: Date(),
            activityState: state,
            stressExplanation: stressVM.explanation,
            stressEstimate: stressVM.stressResult
        )
        guard vm.addEntry(entry) else { return }
        selectedState = nil
        stressVM.dismissResult()
    }
}

// MARK: - Stress Measurement Content (Tap)

private struct TapStressContentView: View {
    @ObservedObject var vm: HeartRateViewModel
    @ObservedObject var tapStressVM: TapStressViewModel
    @State private var selectedState: MeasurementState? = nil
    let onStart: () -> Void

    private var totalForCurrentPhase: Int {
        switch tapStressVM.phase {
        case .measuring: return 60
        default: return 0
        }
    }

    var body: some View {
        ZStack {
            VStack(spacing: 16) {
                if tapStressVM.phase == .idle {
                    VStack(spacing: 16) {
                        Image(systemName: "hand.tap.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(.red.opacity(0.85))
                            .padding(.bottom, 4)

                        Text("Stress Measurement")
                            .font(.title2)
                            .fontWeight(.bold)

                        Text("Find your pulse on your neck or wrist, then tap the heart in rhythm for 60 seconds to estimate stress on this device.")
                            .multilineTextAlignment(.center)
                            .foregroundColor(.secondary)
                            .padding(.horizontal)

                        Button {
                            onStart()
                            tapStressVM.startSession()
                        } label: {
                            Label("Start Stress Session", systemImage: "play.fill")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.red)
                        .padding(.horizontal, 56)
                        .padding(.top, 8)
                    }
                    .frame(maxHeight: .infinity, alignment: .center)

                } else if tapStressVM.phase == .measuring {
                    VStack(spacing: 16) {
                        Spacer()

                        HeartTimerView(
                            heartScale: tapStressVM.heartScale,
                            secondsLeft: tapStressVM.secondsLeft,
                            totalSeconds: totalForCurrentPhase,
                            heartSize: 126,
                            color: .purple,
                            heartIconScale: 0.78
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            tapStressVM.recordTap()
                        }

                        Group {
                            if tapStressVM.canShowBPM, let bpm = tapStressVM.currentBPM {
                                Text("\(bpm) BPM")
                                    .font(.system(size: 42, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                            } else if !tapStressVM.hasTapped {
                                Text("Tap the heart to begin…")
                                    .foregroundColor(.secondary)
                            } else {
                                Text("Keep tapping in rhythm…")
                                    .foregroundColor(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 68, alignment: .top)

                        Spacer()
                    }

                } else if tapStressVM.phase == .finished {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 20) {
                                if let bpm = tapStressVM.currentBPM {
                                    HStack(spacing: 6) {
                                        Image(systemName: "heart.fill")
                                            .foregroundStyle(.red)
                                        Text("\(bpm) BPM")
                                            .font(.title3.weight(.semibold))
                                            .monospacedDigit()
                                    }
                                    .foregroundStyle(.secondary)
                                }

                                if tapStressVM.isPredicting {
                                    ProgressView("Analyzing on this device…")
                                } else if let result = tapStressVM.stressResult {
                                    VStack(spacing: 4) {
                                        Text(result.percentage / 100, format: .percent.precision(.fractionLength(0...1)))
                                            .font(.system(size: 48, weight: .bold, design: .rounded))
                                            .foregroundStyle(result.band.color)
                                            .accessibilityAddTraits(.isHeader)

                                        Text("\(result.band.rawValue) estimated stress")
                                            .font(.title3.weight(.semibold))
                                    }

                                    StressExplanationView(
                                        estimate: result,
                                        explanation: tapStressVM.explanation,
                                        onSHAPExpanded: {
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                                withAnimation(.easeInOut(duration: 0.3)) {
                                                    proxy.scrollTo("shapDetailsBottom", anchor: .bottom)
                                                }
                                            }
                                        }
                                    )
                                    .padding(16)
                                    .glassCard(cornerRadius: 16)

                                    if tapStressVM.isWritingExplanation {
                                        ProgressView("Writing an Apple Intelligence explanation…")
                                            .font(.footnote)
                                    }
                                } else if let predictionError = tapStressVM.errorMessage {
                                    Text(predictionError)
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.center)
                                }

                                if let bpm = tapStressVM.currentBPM {
                                    MeasurementStatePromptCard(bpm: bpm, selectedState: $selectedState)

                                    Button(action: saveFinishedTapStressMeasurement) {
                                        Label(
                                            tapStressVM.stressResult == nil && !tapStressVM.isPredicting
                                                ? "Save Heart Rate" : "Save Measurement",
                                            systemImage: "checkmark"
                                        )
                                        .fontWeight(.semibold)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                    }
                                    .buttonStyle(.glassProminent)
                                    .tint(.red)
                                    .disabled(selectedState == nil || tapStressVM.isPredicting)
                                }

                                Button("Measure Again", action: tapStressVM.dismissResult)
                            }
                            .padding(.horizontal, 24)
                            .padding(.vertical, 24)
                            .frame(maxWidth: .infinity, minHeight: 400)
                        }
                    }
                }

                Spacer()

                Group {
                    if tapStressVM.phase == .measuring {
                        LiquidGlassStopButton {
                            tapStressVM.stopSession()
                        }
                    }
                }
                .padding(.bottom, 44)
            }
        }
        .onChange(of: tapStressVM.phase) { _, newPhase in
            if newPhase != .finished {
                selectedState = nil
            }
        }
    }

    private func saveFinishedTapStressMeasurement() {
        guard let bpm = tapStressVM.currentBPM, let state = selectedState else { return }
        let entry = HeartRateEntry(
            bpm: bpm,
            date: Date(),
            activityState: state,
            stressExplanation: tapStressVM.explanation,
            stressEstimate: tapStressVM.stressResult
        )
        guard vm.addEntry(entry) else { return }
        selectedState = nil
        tapStressVM.dismissResult()
    }
}

// MARK: - Heart Rate Measurement Content (Tap)

private struct TapContentView: View {
    @ObservedObject var vm: HeartRateViewModel
    @State private var selectedState: MeasurementState? = nil
    let onStart: () -> Void

    private var totalForCurrentPhase: Int {
        switch vm.phase {
        case .measuring: return 12
        default: return 0
        }
    }

    var body: some View {
        VStack(spacing: 24) {
            switch vm.phase {
            case .idle:
                VStack(spacing: 16) {
                    Image(systemName: "hand.tap.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(.red.opacity(0.85))
                        .padding(.bottom, 4)

                    Text("Heart Rate Measurement")
                        .font(.title2)
                        .fontWeight(.bold)

                    Text("Find your pulse on your neck or wrist, then tap the heart in rhythm for 12 seconds.")
                        .multilineTextAlignment(.center)
                        .foregroundColor(.secondary)
                        .padding(.horizontal)

                    Button {
                        onStart()
                        vm.startSession()
                    } label: {
                        Label("Start Heart Rate Session", systemImage: "play.fill")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
                    .padding(.horizontal, 56)
                    .padding(.top, 8)
                }
                .frame(maxHeight: .infinity, alignment: .center)

            case .measuring:
                VStack(spacing: 16) {
                    Spacer()

                    HeartTimerView(
                        heartScale: vm.heartScale,
                        secondsLeft: vm.secondsLeft,
                        totalSeconds: totalForCurrentPhase,
                        heartSize: 126,
                        color: .red,
                        heartIconScale: 0.78
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        vm.recordTap()
                    }

                    Group {
                        if let bpm = vm.currentBPM, vm.canShowBPM {
                            Text("\(bpm) BPM")
                                .font(.system(size: 42, weight: .bold, design: .rounded))
                                .monospacedDigit()
                        } else if !vm.hasTapped {
                            Text("Tap the heart to begin…")
                                .foregroundColor(.secondary)
                        } else {
                            Text("Keep tapping…")
                                .foregroundColor(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 68, alignment: .top)

                    Spacer()

                    LiquidGlassStopButton {
                        vm.stopSession()
                    }
                    .padding(.bottom, 28)
                }

            case .finished:
                VStack(spacing: 16) {
                    if let bpm = vm.currentBPM {
                        Text("\(bpm) BPM")
                            .font(.system(size: 42, weight: .bold, design: .rounded))

                        MeasurementStatePromptCard(
                            bpm: bpm,
                            selectedState: $selectedState
                        )
                        .padding(.horizontal, 8)

                        Button {
                            saveFinishedTapMeasurement(bpm: bpm)
                        } label: {
                            Label("Save Measurement", systemImage: "checkmark")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.red)
                        .disabled(selectedState == nil)
                        .padding(.horizontal, 56)
                    } else {
                        Text("No data recorded")
                            .foregroundColor(.secondary)
                        Button {
                            vm.startNewSession()
                        } label: {
                            Label("Try Again", systemImage: "arrow.counterclockwise")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.red)
                        .padding(.horizontal, 56)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }

            Spacer()
        }
        .padding()
        .onChange(of: vm.phase) { _, newPhase in
            if newPhase != .finished {
                selectedState = nil
            }
        }
    }

    private func saveFinishedTapMeasurement(bpm: Int) {
        guard let state = selectedState else { return }
        let entry = HeartRateEntry(bpm: bpm, date: Date(), activityState: state)
        guard vm.addEntry(entry) else { return }
        selectedState = nil
        vm.startNewSession()
    }
}

// MARK: - Heart Rate Measurement Content (Camera)

private struct CameraContentView: View {
    @ObservedObject var vm: HeartRateViewModel
    @ObservedObject var autoVM: AutoHeartRateViewModel
    @AppStorage("enableTapMeasurement") private var enableTapMeasurement = false
    @State private var selectedState: MeasurementState? = nil
    let onStart: () -> Void

    private var totalForCurrentPhase: Int {
        switch autoVM.phase {
        case .measuring: return 12
        default: return 0
        }
    }

    var body: some View {
        ZStack {
            VStack(spacing: 16) {
                if autoVM.phase == .idle {
                    VStack(spacing: 16) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(.red.opacity(0.85))
                            .padding(.bottom, 4)

                        Text("Heart Rate Measurement")
                            .font(.title2)
                            .fontWeight(.bold)

                        Text("Place your fingertip over the camera and keep it still. The 12-second timer starts after detecting your first beats.")
                            .multilineTextAlignment(.center)
                            .foregroundColor(.secondary)
                            .padding(.horizontal)

                        Button {
                            onStart()
                            autoVM.startSession()
                        } label: {
                            Label("Start Heart Rate Session", systemImage: "play.fill")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.red)
                        .padding(.horizontal, 56)
                        .padding(.top, 8)
                    }
                    .frame(maxHeight: .infinity, alignment: .center)

                } else if autoVM.phase == .measuring {
                    VStack(spacing: 16) {
                        Spacer()

                        ZStack {
                            CameraPreview(session: autoVM.session)
                                .frame(width: 180, height: 180)
                                .clipShape(Circle())

                            HeartTimerView(
                                heartScale: autoVM.heartScale,
                                secondsLeft: autoVM.secondsLeft,
                                totalSeconds: totalForCurrentPhase,
                                heartSize: 126,
                                color: .red,
                                showHeart: autoVM.secondsLeft > 0,
                                heartIconScale: 0.78
                            )
                        }

                        Group {
                            if autoVM.canShowBPM, let bpm = autoVM.currentBPM {
                                Text("\(bpm) BPM")
                                    .font(.system(size: 42, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                            } else {
                                Text("Calibrating… keep fingertip on camera")
                                    .foregroundColor(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 68, alignment: .top)

                        Spacer()
                    }

                } else if autoVM.phase == .finished {
                    VStack(spacing: 16) {
                        if let bpm = autoVM.currentBPM {
                            Text("\(bpm) BPM")
                                .font(.system(size: 42, weight: .bold, design: .rounded))

                            MeasurementStatePromptCard(
                                bpm: bpm,
                                selectedState: $selectedState
                            )
                            .padding(.horizontal, 24)

                            Button {
                                saveFinishedCameraMeasurement(bpm: bpm)
                            } label: {
                                Label("Save Measurement", systemImage: "checkmark")
                                    .fontWeight(.semibold)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.glassProminent)
                            .tint(.red)
                            .disabled(selectedState == nil)
                            .padding(.horizontal, 56)
                        } else {
                            Text("No result")
                                .foregroundColor(.secondary)
                            Button {
                                autoVM.phase = .idle
                            } label: {
                                Label("Try Again", systemImage: "arrow.counterclockwise")
                                    .fontWeight(.semibold)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.glassProminent)
                            .tint(.red)
                            .padding(.horizontal, 56)
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .center)
                }

                Spacer()

                // Bottom-fixed stop button during measurement
                Group {
                    if autoVM.phase == .measuring {
                        LiquidGlassStopButton {
                            autoVM.stopSessionEarly()
                        }
                    }
                }
                .padding(.bottom, enableTapMeasurement ? 44 : 24)
            }
        }
        .onChange(of: autoVM.phase) { _, newPhase in
            if newPhase != .finished {
                selectedState = nil
            }
        }
        .alert("Flash Unavailable", isPresented: .constant(autoVM.flashUnavailableAlert != nil)) {
            Button("OK") {
                autoVM.flashUnavailableAlert = nil
                autoVM.stopSessionEarly()
            }
        } message: {
            if let alert = autoVM.flashUnavailableAlert {
                Text(alert)
            }
        }
    }

    private func saveFinishedCameraMeasurement(bpm: Int) {
        guard let state = selectedState else { return }
        let entry = HeartRateEntry(bpm: bpm, date: Date(), activityState: state)
        guard vm.addEntry(entry) else { return }
        selectedState = nil
        autoVM.phase = .idle
    }
}

private struct MeasurementStatePromptCard: View {
    let bpm: Int
    @Binding var selectedState: MeasurementState?
    @Environment(\.colorScheme) private var colorScheme

    private var assessment: HeartRateRangeAssessment? {
        guard let selectedState else { return nil }
        return selectedState.assessment(for: bpm)
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("What is your current state?")
                .font(.subheadline.weight(.semibold))

            Picker("Measurement state", selection: $selectedState) {
                Text("Select state").tag(Optional<MeasurementState>.none)
                ForEach(MeasurementState.allCases) { state in
                    Text(state.displayName).tag(Optional(state))
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppPalette.subtleFill(for: colorScheme))
            )

            if let assessment {
                VStack(spacing: 4) {
                    Label(
                        assessment.title,
                        systemImage: assessment.isNormal ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(assessment.isNormal ? .green : .orange)

                    Text(assessment.detail)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
            } else {
                Text("Choose a state to check whether your BPM is in a normal range.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: 16)
    }
}


