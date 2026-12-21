import Foundation
import SwiftUI
import UIKit

// A 60-second window, long enough for the frequency-domain HRV features the
// stress model expects.
final class StressViewModel: PPGMeasurementViewModel {

    // Populated once the API responds.
    @Published var stressResult: StressPredictResponse?
    @Published var isPredicting = false

    private let api = APIService.shared

    init() { super.init(measureDuration: 60) }

    override func reset() {
        super.reset()
        stressResult = nil
        isPredicting = false
    }

    func dismissResult() {
        reset()
        phase = .idle
    }

    // MARK: - Stress prediction

    override func measurementDidFinish() {
        guard let features = HRVFeatures.compute(rrMilliseconds: intervals.map { $0 * 1000.0 }) else {
            errorMessage = "Not enough beats to analyze. Try again."
            return
        }

        isPredicting = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let result = try await self.api.predictStress(features: features)
                self.stressResult = result
            } catch {
                self.errorMessage = "Prediction failed: \(error.localizedDescription)"
            }
            self.isPredicting = false
        }
    }
}

// 60-second manual tap stress session backed by the same backend predictStress API.
final class TapStressViewModel: ObservableObject {
    @Published var phase: SessionPhase = .idle
    @Published var currentBPM: Int? = nil
    @Published var heartScale: CGFloat = 1.0
    @Published var secondsLeft: Int = 0
    @Published var canShowBPM: Bool = false
    @Published var errorMessage: String? = nil
    @Published var stressResult: StressPredictResponse? = nil
    @Published var isPredicting: Bool = false

    private var tapTimes: [Date] = []
    private var validIntervals: [TimeInterval] = []
    private let smoothingWindow = 5
    private let measureDuration: TimeInterval = 60
    private let minValidInterval: TimeInterval = 0.27
    private let maxValidInterval: TimeInterval = 1.50
    private let bpmRevealAfter: TimeInterval = 4.0

    private var phaseTimer: Timer?
    private var countdownTimer: Timer?
    private var bpmRevealTimer: Timer?
    private let beatHaptic = UIImpactFeedbackGenerator(style: .medium)
    private let api = APIService.shared

    var hasTapped: Bool { !tapTimes.isEmpty }

    deinit { invalidateTimers() }

    func startSession() {
        reset()
        phase = .measuring
        beatHaptic.prepare()
    }

    func recordTap() {
        guard phase == .measuring else { return }
        let now = Date()

        if tapTimes.isEmpty {
            startPhase(duration: measureDuration)
            scheduleBPMReveal(after: bpmRevealAfter)
        }

        tapTimes.append(now)

        if let last = tapTimes.dropLast().last {
            let interval = now.timeIntervalSince(last)
            guard interval >= minValidInterval, interval <= maxValidInterval else { return }
            validIntervals.append(interval)
            currentBPM = computeAverageBPM(from: Array(validIntervals.suffix(smoothingWindow)))
            pulseHeart()
        }
    }

    func stopSession() {
        reset()
        phase = .idle
    }

    func dismissResult() {
        reset()
        phase = .idle
    }

    private func finishMeasuring() {
        invalidateTimers()
        currentBPM = computeAverageBPM(from: validIntervals)
        phase = .finished

        guard let features = HRVFeatures.compute(rrMilliseconds: validIntervals.map { $0 * 1000.0 }) else {
            errorMessage = "Not enough beats to analyze. Try again."
            return
        }

        isPredicting = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let result = try await self.api.predictStress(features: features)
                self.stressResult = result
            } catch {
                self.errorMessage = "Prediction failed: \(error.localizedDescription)"
            }
            self.isPredicting = false
        }
    }

    private func startPhase(duration: TimeInterval) {
        secondsLeft = Int(duration)
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            guard let self else { return }
            self.secondsLeft -= 1
            if self.secondsLeft <= 0 { t.invalidate() }
        }

        phaseTimer?.invalidate()
        phaseTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            guard let self, self.phase == .measuring else { return }
            self.finishMeasuring()
        }
    }

    private func scheduleBPMReveal(after delay: TimeInterval) {
        canShowBPM = false
        bpmRevealTimer?.invalidate()
        bpmRevealTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.canShowBPM = true
        }
    }

    private func pulseHeart() {
        beatHaptic.impactOccurred()
        beatHaptic.prepare()
        withAnimation(.easeInOut(duration: 0.12)) {
            self.heartScale = 1.2
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            withAnimation(.easeInOut(duration: 0.12)) {
                self.heartScale = 1.0
            }
        }
    }

    private func computeAverageBPM(from intervals: [TimeInterval]) -> Int? {
        guard !intervals.isEmpty else { return nil }
        let avg = intervals.reduce(0, +) / Double(intervals.count)
        guard avg > 0 else { return nil }
        return Int(60.0 / avg)
    }

    private func reset() {
        invalidateTimers()
        currentBPM = nil
        heartScale = 1.0
        secondsLeft = 0
        canShowBPM = false
        errorMessage = nil
        stressResult = nil
        isPredicting = false
        tapTimes.removeAll()
        validIntervals.removeAll()
    }

    private func invalidateTimers() {
        phaseTimer?.invalidate(); phaseTimer = nil
        countdownTimer?.invalidate(); countdownTimer = nil
        bpmRevealTimer?.invalidate(); bpmRevealTimer = nil
    }
}
