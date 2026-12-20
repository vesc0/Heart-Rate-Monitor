import SwiftUI

extension StressBand {
    var color: Color {
        switch self {
        case .low: .green
        case .moderate: .orange
        case .high: .red
        }
    }

    var statusLabel: String {
        switch self {
        case .low: "Good · Relaxed"
        case .moderate: "Fair · Mild Strain"
        case .high: "Elevated · High Load"
        }
    }

    var symbolName: String {
        switch self {
        case .low: "checkmark.seal.fill"
        case .moderate: "exclamationmark.circle.fill"
        case .high: "exclamationmark.triangle.fill"
        }
    }

    var plainMeaning: String {
        switch self {
        case .low:
            "Your pulse rhythm looks calm and steady. Healthy variation between beats typically points to a relaxed, well-recovered state."
        case .moderate:
            "Your pulse shows moderate signs of alertness or load. This is common during busy periods, after caffeine, light activity, or less sleep."
        case .high:
            "Your pulse rhythm shows stronger signs of strain right now. Tighter, less varied beat timing often appears when your body is tense or working hard."
        }
    }

    var suggestion: String {
        switch self {
        case .low:
            "This is a good baseline. Keep up whatever is helping you stay rested."
        case .moderate:
            "A brief break, hydration, or a few slow exhales can help ease mild strain."
        case .high:
            "Try sitting quietly for a few minutes of slow, deep breathing, then re-measure if you'd like to check again."
        }
    }
}

struct StressExplanationView: View {
    let estimate: StressEstimate
    let explanation: String?
    var onSHAPExpanded: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @State private var showSHAPDetails = false

    private var clampedFraction: CGFloat {
        CGFloat(min(max(estimate.percentage / 100.0, 0.0), 1.0))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Verdict badge + score bar
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: estimate.band.symbolName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(estimate.band.color)
                    Text(estimate.band.statusLabel)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(estimate.band.color)
                    Spacer()
                    Text(estimate.percentage / 100, format: .percent.precision(.fractionLength(0...1)))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(estimate.band.color)
                }

                stressRangeBar
            }

            // Plain-language explanation of what this means
            VStack(alignment: .leading, spacing: 8) {
                Text(estimate.band.plainMeaning)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lightbulb.fill")
                        .font(.caption)
                        .foregroundStyle(estimate.band.color)
                        .padding(.top, 2)
                    Text(estimate.band.suggestion)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppPalette.subtleFill(for: colorScheme))
                )
            }

            // Brief pulse-signal / Apple Intelligence summary
            if let explanation {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Apple Intelligence", systemImage: "apple.intelligence")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(explanation)
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if !estimate.topContributions.isEmpty {
                Text(estimate.contributorSummary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // On-demand SHAP toggle & details
            if !estimate.topContributions.isEmpty {
                Divider()

                Button {
                    let willExpand = !showSHAPDetails
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        showSHAPDetails = willExpand
                    }
                    if willExpand {
                        onSHAPExpanded?()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AppPalette.accentRed)
                        Text("SHAP Contributions")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(showSHAPDetails ? "Hide" : "More")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(showSHAPDetails ? 180 : 0))
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showSHAPDetails ? "Hide SHAP contributions" : "Show SHAP contributions")

                if showSHAPDetails {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Model baseline: \(estimate.baseline, format: .percent.precision(.fractionLength(1))). Each pulse metric shifted the estimate up (+) or down (−) in percentage points:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        ForEach(estimate.topContributions) { item in
                            let points = item.percentagePoints
                            let direction = points > 0 ? "raised" : "lowered"
                            let magnitude = abs(points).formatted(.number.precision(.fractionLength(1)))
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.metric.displayName)
                                        .font(.subheadline.weight(.medium))
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text(item.metric.definition.meaning.prefix(1).uppercased() + item.metric.definition.meaning.dropFirst())
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 8)
                                Text("\(points > 0 ? "+" : "−")\(magnitude) pp")
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(points > 0 ? Color.orange : Color.teal)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(item.metric.displayName) \(direction) the estimate by \(magnitude) percentage points")
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(AppPalette.subtleFill(for: colorScheme))
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }

            Text("Wellness estimate from camera pulse timing — not a medical diagnosis.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .id("shapDetailsBottom")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var stressRangeBar: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let width = geo.size.width
                let markerX = min(max(width * clampedFraction, 7), max(7, width - 7))
                ZStack(alignment: .leading) {
                    HStack(spacing: 2) {
                        Capsule()
                            .fill(Color.green.opacity(0.65))
                            .frame(width: width * 0.40)
                        Capsule()
                            .fill(Color.orange.opacity(0.65))
                            .frame(width: width * 0.30)
                        Capsule()
                            .fill(Color.red.opacity(0.65))
                    }
                    .frame(height: 6)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 14, height: 14)
                        .overlay(
                            Circle()
                                .strokeBorder(estimate.band.color, lineWidth: 3)
                        )
                        .shadow(color: Color.black.opacity(0.25), radius: 2, y: 1)
                        .position(x: markerX, y: 7)
                }
            }
            .frame(height: 14)

            HStack {
                Text("Low")
                Spacer()
                Text("Moderate")
                Spacer()
                Text("High")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }
}
