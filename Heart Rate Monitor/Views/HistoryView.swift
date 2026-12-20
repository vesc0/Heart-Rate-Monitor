import SwiftUI
import Charts

struct HistoryView: View {
    @ObservedObject var vm: HeartRateViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedEntries = Set<HeartRateEntry.ID>()
    @State private var isSelectionMode = false
    @State private var metricMode: HistoryMetric = .heartRate
    @State private var visibleCount: Int = 20
    @State private var detailedMeasurement: HeartRateEntry? = nil
    @State private var showChartHelp = false

    @State private var monthOffset: Int = 0   // 0 = current month, -1 = previous month
    @State private var selectedDay: Date? = nil

    private var calendar: Calendar {
        var cal = Calendar.current
        cal.firstWeekday = 2 // Monday
        return cal
    }
    private var todayStart: Date { calendar.startOfDay(for: Date()) }

    #if DEBUG
    private var shouldSeed: Bool {
        vm.log.isEmpty
    }

    private func seedSampleDataIfNeeded() {
        guard shouldSeed else { return }
        var entries: [HeartRateEntry] = []

        let daysBack = 135
        for d in 0..<daysBack {
            guard let dayDate = calendar.date(byAdding: .day, value: -d, to: todayStart) else { continue }
            let count = Int.random(in: 1...3)
            let baseline = 68 + Int(6 * sin(Double(d) / 9.0))
            for i in 0..<count {
                let bpm = max(45, min(160, baseline + Int.random(in: -12...14)))
                let hour = [9, 14, 20].randomElement() ?? 12
                let minute = Int.random(in: 0..<60)
                var comps = calendar.dateComponents([.year, .month, .day], from: dayDate)
                comps.hour = hour + i
                comps.minute = minute
                let ts = calendar.date(from: comps) ?? dayDate

                // Include stress demo entries so Stress monthly mode has data too.
                let stress = Bool.random() ? Int.random(in: 18...92) : nil
                let state = MeasurementState.allCases.randomElement()
                entries.append(HeartRateEntry(bpm: bpm, date: ts, stressLevel: stress, activityState: state))
            }
        }
        entries.sort { $0.date > $1.date }
        vm.seedDemoEntries(entries)
    }
    #endif

    private var heartRateDailyRangesAll: [DailyMetricRange] {
        let grouped = Dictionary(grouping: vm.log) { entry in
            calendar.startOfDay(for: entry.date)
        }
        .map { (dayStart, entries) -> DailyMetricRange in
            let values = entries.map(\.bpm)
            let minValue = values.min() ?? 0
            let maxValue = values.max() ?? 0
            let avgValue: Int = {
                guard !values.isEmpty else { return 0 }
                return values.reduce(0, +) / values.count
            }()
            return DailyMetricRange(day: dayStart, min: minValue, max: maxValue, avg: avgValue)
        }
        .sorted { $0.day < $1.day }
        return grouped
    }

    private var stressDailyRangesAll: [DailyMetricRange] {
        let stressEntries = vm.log.compactMap { entry -> (Date, Int)? in
            guard let pct = entry.stressLevel else { return nil }
            return (entry.date, pct)
        }

        let grouped = Dictionary(grouping: stressEntries) { pair in
            calendar.startOfDay(for: pair.0)
        }
        .map { (dayStart, entries) -> DailyMetricRange in
            let values = entries.map { $0.1 }
            let minValue = values.min() ?? 0
            let maxValue = values.max() ?? 0
            let avgValue: Int = {
                guard !values.isEmpty else { return 0 }
                return values.reduce(0, +) / values.count
            }()
            return DailyMetricRange(day: dayStart, min: minValue, max: maxValue, avg: avgValue)
        }
        .sorted { $0.day < $1.day }
        return grouped
    }

    private var currentMonthStart: Date {
        let comps = calendar.dateComponents([.year, .month], from: todayStart)
        let startOfCurrent = calendar.date(from: comps) ?? todayStart
        return calendar.date(byAdding: .month, value: monthOffset, to: startOfCurrent) ?? startOfCurrent
    }

    private var currentMonthRange: (start: Date, end: Date) {
        let start = currentMonthStart
        let end = calendar.date(byAdding: DateComponents(month: 1, day: -1), to: start) ?? start
        return (start, end)
    }

    private var monthDays: [Date] {
        let (start, end) = currentMonthRange
        var days: [Date] = []
        var cur = start
        while cur <= end {
            days.append(cur)
            cur = calendar.date(byAdding: .day, value: 1, to: cur) ?? cur.addingTimeInterval(86400)
        }
        return days
    }

    private var monthlyTickDays: [Date] {
        let (start, end) = currentMonthRange
        var ticks: [Date] = []
        ticks.append(start)
        if let d10 = calendar.date(byAdding: .day, value: 9, to: start) { ticks.append(d10) }
        if let d20 = calendar.date(byAdding: .day, value: 19, to: start) { ticks.append(d20) }
        ticks.append(end)
        return ticks
    }

    private var dailyRangesForCurrentMonth: [DailyMetricRange] {
        let source = metricMode == .heartRate ? heartRateDailyRangesAll : stressDailyRangesAll
        let dict = Dictionary(uniqueKeysWithValues: source.map { ($0.day, $0) })
        return monthDays.compactMap { dict[$0] }
    }

    private var hasChartDataForCurrentPeriod: Bool {
        dailyRangesForCurrentMonth.contains { $0.min != 0 || $0.max != 0 }
    }

    private var monthStats: PeriodStats? {
        aggregateStats(for: dailyRangesForCurrentMonth)
    }

    private func aggregateStats(for days: [DailyMetricRange]) -> PeriodStats? {
        guard !days.isEmpty else { return nil }
        let dayMins = days.map(\.min).filter { $0 > 0 }
        let dayMaxs = days.map(\.max).filter { $0 > 0 }
        let dayAvgs = days.map(\.avg).filter { $0 > 0 }
        guard !dayMins.isEmpty, !dayMaxs.isEmpty, !dayAvgs.isEmpty else { return nil }
        let minVal = dayMins.min() ?? 0
        let maxVal = dayMaxs.max() ?? 0
        let avgVal = dayAvgs.reduce(0, +) / dayAvgs.count
        return PeriodStats(min: minVal, avg: avgVal, max: maxVal)
    }

    private var displayStats: PeriodStats? {
        if let sel = selectedDay,
           let day = dailyRangesForCurrentMonth.first(where: { calendar.isDate($0.day, inSameDayAs: sel) }) {
            return PeriodStats(min: day.min, avg: day.avg, max: day.max)
        }
        return monthStats
    }

    private var filteredMeasurements: [HeartRateEntry] {
        let (start, end) = currentMonthRange
        let base = vm.log.filter { $0.date >= start && $0.date <= end.addingTimeInterval(24 * 60 * 60 - 1) }
        let metricFiltered: [HeartRateEntry] = {
            switch metricMode {
            case .heartRate:
                return base
            case .stress:
                return base.filter { $0.stressLevel != nil }
            }
        }()

        if let sel = selectedDay {
            let startSel = sel
            let endSel = sel.addingTimeInterval(24 * 60 * 60 - 1)
            return metricFiltered.filter { $0.date >= startSel && $0.date <= endSel }
        }

        return metricFiltered
    }

    private var sortedFilteredMeasurements: [HeartRateEntry] {
        filteredMeasurements.sorted { $0.date > $1.date }
    }

    private var pagedLog: [HeartRateEntry] {
        let end = min(visibleCount, filteredMeasurements.count)
        return Array(sortedFilteredMeasurements.prefix(end))
    }

    private var hasMore: Bool {
        visibleCount < filteredMeasurements.count
    }

    private let pageSize = 20

    private var periodTitle: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "LLLL yyyy"
        return fmt.string(from: currentMonthStart)
    }

    private var allFilteredSelected: Bool {
        !filteredMeasurements.isEmpty && filteredMeasurements.allSatisfy { selectedEntries.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppAmbientBackground()

                Group {
                    if vm.log.isEmpty {
                        GeometryReader { proxy in
                            ScrollView {
                                VStack(spacing: 8) {
                                    Text("No Records")
                                        .font(.title2)
                                        .foregroundColor(.secondary)
                                    Text("Records will appear here after you complete a measurement.")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal)

                                    #if DEBUG
                                    Button("Load Demo Data") {
                                        seedSampleDataIfNeeded()
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.red)
                                    .padding(.top, 8)
                                    #endif
                                }
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: proxy.size.height, alignment: .center)
                                .padding()
                            }
                            .scrollBounceBehavior(.basedOnSize)
                            .scrollIndicators(.hidden)
                        }
                    } else {
                        List {
                            Section {
                                AccentPillPicker(
                                    options: HistoryMetric.allCases,
                                    selection: $metricMode,
                                    title: \.rawValue
                                )
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 10, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)

                                chartCard
                                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(Color.clear)

                                if let stats = displayStats {
                                    HStack(spacing: 10) {
                                        statPillLarge(title: "Min", value: stats.min)
                                        statPillLarge(title: "Avg", value: stats.avg)
                                        statPillLarge(title: "Max", value: stats.max)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(Color.clear)
                                }
                            }

                            if !pagedLog.isEmpty {
                                Section {
                                    ForEach(pagedLog) { entry in
                                        measurementRow(for: entry)
                                            .padding(.vertical, 13)
                                            .padding(.horizontal, 16)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .frame(minHeight: 76)
                                            .glassCard(cornerRadius: 16)
                                            .listRowBackground(Color.clear)
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                if isSelectionMode {
                                                    if selectedEntries.contains(entry.id) {
                                                        selectedEntries.remove(entry.id)
                                                    } else {
                                                        selectedEntries.insert(entry.id)
                                                    }
                                                } else {
                                                    detailedMeasurement = entry
                                                }
                                            }
                                            .onAppear {
                                                loadMoreIfNeeded(currentItem: entry)
                                            }
                                    }
                                    .onDelete { offsets in
                                        let toDelete = Set(offsets.map { pagedLog[$0].id })
                                        vm.deleteEntries(ids: toDelete)
                                        updateVisibleCountForFilter()
                                    }
                                    .listRowSeparator(.hidden)
                                } header: {
                                    HStack(spacing: 12) {
                                        Text(measurementsHeaderTitle)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                        Spacer()
                                        if isSelectionMode {
                                            Button("Cancel") {
                                                isSelectionMode = false
                                                selectedEntries.removeAll()
                                            }
                                            .buttonStyle(.plain)

                                            Button(allFilteredSelected ? "Deselect All" : "Select All") {
                                                if allFilteredSelected {
                                                    selectedEntries.removeAll()
                                                } else {
                                                    selectedEntries = Set(filteredMeasurements.map(\.id))
                                                }
                                            }
                                            .buttonStyle(.plain)

                                            Button("Delete") {
                                                vm.deleteEntries(ids: selectedEntries)
                                                isSelectionMode = false
                                                selectedEntries.removeAll()
                                                updateVisibleCountForFilter()
                                            }
                                            .buttonStyle(.plain)
                                            .foregroundStyle(selectedEntries.isEmpty ? Color.secondary : Color.red)
                                            .opacity(selectedEntries.isEmpty ? 0.32 : 1.0)
                                            .disabled(selectedEntries.isEmpty)
                                        } else if !filteredMeasurements.isEmpty {
                                            Button("Select") {
                                                isSelectionMode = true
                                            }
                                            .buttonStyle(.plain)
                                            .foregroundStyle(AppPalette.accentRed)
                                        }
                                    }
                                    .textCase(nil)
                                    .font(.footnote.weight(.semibold))
                                }
                                .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                            }
                        }
                        .listStyle(.grouped)
                        .scrollContentBackground(.hidden)
                    }
                }
            }
            .navigationTitle("Stats")
            .navigationBarTitleDisplayMode(.large)
            .alert(metricMode == .heartRate ? "Heart Rate Chart" : "Stress Chart", isPresented: $showChartHelp) {
                Button("Done", role: .cancel) {}
            } message: {
                if metricMode == .heartRate {
                    Text("Each capsule shows your daily heart rate range (min to max) with a dot for the daily average. Dashed line = monthly average.\n\nGreen: 60–100 BPM · Yellow: 50–59 or 101–110 · Red: below 50 or above 110.\n\nTap any day to filter measurements.")
                } else {
                    Text("Each capsule shows your daily estimated stress range (min to max) with a dot for the daily average. Dashed line = monthly average.\n\nGreen: 0–39% (Low) · Orange: 40–69% (Moderate) · Red: 70–100% (High).\n\nTap any day to filter measurements.")
                }
            }
        }
        .sheet(item: $detailedMeasurement) { entry in
            MeasurementDetailView(entry: entry)
        }
        .onChange(of: vm.log) { _, _ in
            updateVisibleCountForFilter()
            selectedEntries = selectedEntries.filter { id in vm.log.contains(where: { $0.id == id }) }
        }
        .onChange(of: metricMode) { _, _ in
            selectedDay = nil
            updateVisibleCountForFilter(resetToFirstPage: true)
        }
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button {
                    withAnimation(.easeInOut) {
                        monthOffset -= 1
                        selectedDay = nil
                        updateVisibleCountForFilter(resetToFirstPage: true)
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                Text(periodTitle)
                    .font(.headline)

                Spacer()

                HStack(spacing: 4) {
                    Button {
                        withAnimation(.easeInOut) {
                            monthOffset = min(0, monthOffset + 1)
                            selectedDay = nil
                            updateVisibleCountForFilter(resetToFirstPage: true)
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(monthOffset == 0)
                    .opacity(monthOffset == 0 ? 0.35 : 1)

                    Button {
                        showChartHelp = true
                    } label: {
                        Image(systemName: "info.circle")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("About chart")
                }
            }

            HStack(spacing: 14) {
                if let selectedDay {
                    Text("Filtered to \(selectedDay.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            self.selectedDay = nil
                            updateVisibleCountForFilter(resetToFirstPage: true)
                        }
                    } label: {
                        Text("Clear")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .frame(height: 18)

            if hasChartDataForCurrentPeriod {
                chartView()
                    .frame(height: 224)
            } else {
                Text("No data in this period.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 48)
                    .contentShape(Rectangle())
                    .overlay(
                        ChartInteractionOverlay(
                            onTap: { _ in },
                            onSwipeLeft: { navigateMonth(by: 1) },
                            onSwipeRight: { navigateMonth(by: -1) }
                        )
                    )
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 18)
    }
}

private enum HistoryMetric: String, CaseIterable, Identifiable {
    case heartRate = "Heart Rate"
    case stress = "Stress"
    var id: String { rawValue }
}

private struct DailyMetricRange: Identifiable, Equatable {
    var id: Date { day }
    let day: Date
    let min: Int
    let max: Int
    let avg: Int
}

private struct PeriodStats {
    let min: Int
    let avg: Int
    let max: Int
}

private extension HistoryView {
    // Clean, modern 3-zone chart palette (lighter near normal, deeper further away)
    static let emeraldLight = (r: 0.24, g: 0.88, b: 0.56)
    static let emeraldDeep = (r: 0.10, g: 0.72, b: 0.44)
    static let amberLight = (r: 1.00, g: 0.84, b: 0.30)
    static let amberDark = (r: 0.84, g: 0.44, b: 0.04)
    static let roseLight = (r: 1.00, g: 0.38, b: 0.46)
    static let roseDark = (r: 0.68, g: 0.07, b: 0.16)

    var chartGridColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.08)
    }

    var avgLineColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.42)
            : Color.black.opacity(0.32)
    }

    func lerpColor(_ a: (r: Double, g: Double, b: Double), _ b: (r: Double, g: Double, b: Double), t: Double) -> Color {
        let clamped = min(max(t, 0.0), 1.0)
        return Color(
            red: a.r + (b.r - a.r) * clamped,
            green: a.g + (b.g - a.g) * clamped,
            blue: a.b + (b.b - a.b) * clamped
        )
    }

    func zoneColor(for value: Double) -> Color {
        switch metricMode {
        case .heartRate:
            if value >= 60 && value <= 100 {
                // Normal zone: gentle depth slightly toward edges of 60..100
                let distFromCenter = abs(value - 80.0) / 20.0
                return lerpColor(Self.emeraldLight, Self.emeraldDeep, t: distFromCenter * 0.45)
            } else if value >= 50 && value < 60 {
                // Darker yellow further below 60 (toward 50)
                let t = (60.0 - value) / 10.0
                return lerpColor(Self.amberLight, Self.amberDark, t: t)
            } else if value > 100 && value <= 110 {
                // Darker yellow further above 100 (toward 110)
                let t = (value - 100.0) / 10.0
                return lerpColor(Self.amberLight, Self.amberDark, t: t)
            } else if value < 50 {
                // Darker red further below 50
                let t = (50.0 - value) / 15.0
                return lerpColor(Self.roseLight, Self.roseDark, t: t)
            } else {
                // Darker red further above 110
                let t = (value - 110.0) / 35.0
                return lerpColor(Self.roseLight, Self.roseDark, t: t)
            }
        case .stress:
            if value < 40 {
                // Normal low-stress zone
                let t = value / 40.0
                return lerpColor(Self.emeraldLight, Self.emeraldDeep, t: t * 0.45)
            } else if value < 70 {
                // Darker yellow/amber as stress rises from 40 toward 70
                let t = (value - 40.0) / 30.0
                return lerpColor(Self.amberLight, Self.amberDark, t: t)
            } else {
                // Darker crimson as stress rises from 70 toward 100
                let t = (value - 70.0) / 30.0
                return lerpColor(Self.roseLight, Self.roseDark, t: t)
            }
        }
    }

    func multiZoneGradient(min minVal: Int, max maxVal: Int, opacity: Double) -> LinearGradient {
        let low = Double(minVal)
        let high = Double(maxVal)
        let span = max(1.0, high - low)

        let thresholds: [Double] = metricMode == .heartRate
            ? [50, 60, 100, 110]
            : [40, 70]

        var locations: [Double] = stride(from: 0.0, through: 1.0, by: 0.05).map { $0 }

        for threshold in thresholds where threshold > low && threshold < high {
            let loc = (high - threshold) / span
            let blendHalf = min(0.06, max(0.025, 4.0 / span))
            locations.append(max(0.0, loc - blendHalf))
            locations.append(min(1.0, loc + blendHalf))
        }

        locations.sort()

        let stops: [Gradient.Stop] = locations.map { loc in
            let value = high - loc * span
            return .init(color: zoneColor(for: value).opacity(0.95 * opacity), location: loc)
        }

        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    func navigateMonth(by delta: Int) {
        let target = min(0, monthOffset + delta)
        guard target != monthOffset else { return }
        withAnimation(.easeInOut(duration: 0.25)) {
            monthOffset = target
            selectedDay = nil
            updateVisibleCountForFilter(resetToFirstPage: true)
        }
    }

    func isSelected(_ day: DailyMetricRange) -> Bool {
        guard let s = selectedDay else { return false }
        return calendar.isDate(s, inSameDayAs: day.day)
    }

    func toggleSelection(for date: Date) {
        withAnimation(.easeInOut(duration: 0.2)) {
            if let s = selectedDay, calendar.isDate(s, inSameDayAs: date) {
                selectedDay = nil
            } else {
                selectedDay = date
            }
            updateVisibleCountForFilter(resetToFirstPage: true)
        }
    }

    func updateVisibleCountForFilter(resetToFirstPage: Bool = false) {
        let total = sortedFilteredMeasurements.count

        guard total > 0 else {
            visibleCount = 0
            return
        }

        if resetToFirstPage || visibleCount == 0 {
            visibleCount = min(pageSize, total)
            return
        }

        visibleCount = min(max(pageSize, visibleCount), total)
    }

    func loadMoreIfNeeded(currentItem item: HeartRateEntry) {
        guard hasMore else { return }
        guard let index = pagedLog.firstIndex(where: { $0.id == item.id }) else { return }

        let thresholdIndex = max(0, pagedLog.count - 4)
        guard index >= thresholdIndex else { return }

        visibleCount = min(visibleCount + pageSize, sortedFilteredMeasurements.count)
    }

    func dayLabel(for date: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "EEE d"
        return df.string(from: date)
    }

    func measurementRow(for entry: HeartRateEntry) -> some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))

        return HStack(spacing: 10) {
            if isSelectionMode {
                Image(systemName: selectedEntries.contains(entry.id) ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selectedEntries.contains(entry.id) ? AppPalette.accentRed : Color.secondary)
            }

            layout {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Image(systemName: "heart.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.red)
                        Text("\(entry.bpm)")
                            .font(.title2.weight(.black))
                            .monospacedDigit()
                            .foregroundStyle(heartRateValueColor(for: entry.bpm))
                        Text("BPM")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    if let stress = entry.stressLevel {
                        let percentage = (Double(stress) / 100).formatted(.percent.precision(.fractionLength(0)))
                        let band = entry.stressEstimate?.band ?? StressBand(percentage: Double(stress))
                        Text("Stress \(percentage)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(band.color)
                            .accessibilityLabel(Text("Estimated stress \(percentage)"))
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                VStack {
                    if let state = entry.activityState {
                        HStack(spacing: 5) {
                            Image(systemName: activityStateIcon(for: state))
                            Text(state.displayName)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(activityStateColor(for: state))
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, alignment: isStacked ? .leading : .center)

                VStack(alignment: isStacked ? .leading : .trailing, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar")
                            .foregroundStyle(.secondary)
                        Text(entry.date, format: .dateTime.month(.abbreviated).day().year())
                    }

                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                        Text(entry.date, style: .time)
                    }
                    .foregroundStyle(.secondary)
                }
                .font(.caption)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: isStacked ? .leading : .trailing)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)

            if !isSelectionMode {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    func activityStateIcon(for state: MeasurementState) -> String {
        switch state {
        case .resting: return "bed.double.fill"
        case .activity: return "figure.run"
        case .recovery: return "heart.circle.fill"
        }
    }

    func activityStateColor(for state: MeasurementState) -> Color {
        switch state {
        case .resting: return .blue
        case .activity: return .orange
        case .recovery: return .mint
        }
    }

    func heartRateBandColor(for bpm: Int) -> Color {
        switch bpm {
        case 60...100: return .green
        case 50...59, 101...110: return .yellow
        default: return .red
        }
    }

    func heartRateValueColor(for bpm: Int) -> Color {
        heartRateBandColor(for: bpm)
    }

    var measurementsHeaderTitle: String {
        let df = DateFormatter()
        df.dateFormat = "LLLL yyyy"
        if let s = selectedDay {
            let dayFmt = DateFormatter()
            dayFmt.dateStyle = .medium
            return "Measurements – \(dayFmt.string(from: s))"
        }
        return "Measurements – \(df.string(from: currentMonthStart))"
    }

    var valueUnitLabel: String {
        metricMode == .heartRate ? "BPM" : "%"
    }

    var chartXDomain: ClosedRange<Date> {
        let (start, end) = currentMonthRange
        let left = calendar.date(byAdding: .hour, value: -14, to: start) ?? start
        let rightPad = calendar.date(byAdding: .hour, value: 36, to: end) ?? end
        return left...rightPad
    }

    @ViewBuilder
    func chartView() -> some View {
        let baseData: [DailyMetricRange] = dailyRangesForCurrentMonth
        let chartData: [DailyMetricRange] = baseData.filter { $0.min != 0 || $0.max != 0 }
        let minDataValue = Double(chartData.map(\.min).min() ?? 50)
        let maxDataValue = Double(chartData.map(\.max).max() ?? 100)

        let heartRateLowerDynamic = floor((minDataValue - 8.0) / 5.0) * 5.0
        let heartRateUpperDynamic = ceil((maxDataValue + 8.0) / 5.0) * 5.0
        let heartRateLower = min(45.0, heartRateLowerDynamic)
        let heartRateUpper = max(115.0, heartRateUpperDynamic)
        let heartRateDomain: ClosedRange<Double> = heartRateLower...heartRateUpper
        let stressDomain: ClosedRange<Double> = 0...100

        let monthAverage = monthStats?.avg

        Chart {
            if let monthAverage {
                RuleMark(y: .value("Monthly Average", Double(monthAverage)))
                    .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                    .foregroundStyle(avgLineColor)
                    .accessibilityHidden(true)
            }

            ForEach(chartData) { day in
                let selected = isSelected(day)
                let alpha: Double = selectedDay == nil ? 1.0 : (selected ? 1.0 : 0.28)
                let barWidth: CGFloat = selected ? 10 : 6.5

                if day.min == day.max {
                    PointMark(
                        x: .value("Day", day.day),
                        y: .value("Avg", Double(day.avg))
                    )
                    .symbolSize(selected ? 76 : 44)
                    .foregroundStyle(zoneColor(for: Double(day.avg)).opacity(alpha))
                    .accessibilityLabel(Text("\(dayLabel(for: day.day)): \(day.avg) \(valueUnitLabel)"))
                } else {
                    RuleMark(
                        x: .value("Day", day.day),
                        yStart: .value("Min", Double(day.min)),
                        yEnd: .value("Max", Double(day.max))
                    )
                    .foregroundStyle(multiZoneGradient(min: day.min, max: day.max, opacity: alpha))
                    .lineStyle(StrokeStyle(lineWidth: barWidth, lineCap: .round))
                    .accessibilityLabel(Text("\(dayLabel(for: day.day)): \(day.min)–\(day.max) \(valueUnitLabel)"))

                    // Middle average dot
                    PointMark(
                        x: .value("Day", day.day),
                        y: .value("Avg", Double(day.avg))
                    )
                    .symbolSize(selected ? 40 : 20)
                    .foregroundStyle(Color.white.opacity(0.95 * alpha))
                    .accessibilityHidden(true)
                }
            }
        }
        .chartXScale(domain: chartXDomain)
        .chartYScale(domain: metricMode == .heartRate ? heartRateDomain : stressDomain)
        .chartXAxis {
            monthlyXAxis()
        }
        .chartYAxis {
            if metricMode == .stress {
                AxisMarks(position: .trailing, values: [0.0, 40.0, 70.0, 100.0]) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1))
                        .foregroundStyle(chartGridColor)
                    if let pct = value.as(Double.self) {
                        AxisValueLabel {
                            Text("\(Int(pct))%")
                                .font(.caption2)
                                .monospacedDigit()
                        }
                    }
                }
            } else {
                AxisMarks(position: .trailing) {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1))
                        .foregroundStyle(chartGridColor)
                    AxisValueLabel()
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { _ in
                Color.clear
                    .allowsHitTesting(false)
                    .background(
                        ChartInteractionOverlay(
                            onTap: { location in
                                guard let tappedDate: Date = proxy.value(atX: location.x) else { return }
                                let dayStart = calendar.startOfDay(for: tappedDate)
                                guard let dayData = dailyRangesForCurrentMonth.first(where: { calendar.isDate($0.day, inSameDayAs: dayStart) }) else { return }
                                guard let dayX: CGFloat = proxy.position(forX: dayData.day) else { return }

                                let dx = abs(dayX - location.x)
                                let xHitSlop: CGFloat = 18
                                guard dx <= xHitSlop else { return }

                                guard
                                    let yMin: CGFloat = proxy.position(forY: Double(dayData.min)),
                                    let yMax: CGFloat = proxy.position(forY: Double(dayData.max))
                                else { return }
                                let yLow = min(yMin, yMax)
                                let yHigh = max(yMin, yMax)
                                let yPadding: CGFloat = 18
                                let yHit = (location.y >= (yLow - yPadding)) && (location.y <= (yHigh + yPadding))
                                guard yHit else { return }

                                toggleSelection(for: dayData.day)
                            },
                            onSwipeLeft: { navigateMonth(by: 1) },
                            onSwipeRight: { navigateMonth(by: -1) }
                        )
                    )
            }
        }
    }

    @AxisContentBuilder
    func monthlyXAxis() -> some AxisContent {
        AxisMarks(values: monthlyTickDays) { value in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 1))
                .foregroundStyle(chartGridColor)
            if let dateValue: Date = value.as(Date.self) {
                let d = calendar.component(.day, from: dateValue)
                AxisValueLabel("\(d)")
            }
        }
    }

    @ViewBuilder
    func statPillLarge(title: String, value: Int) -> some View {
        VStack(spacing: 4) {
            Text(title.uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
            HStack(alignment: .center, spacing: 5) {
                Image(systemName: metricMode == .heartRate ? "heart.fill" : "brain.head.profile")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(metricMode == .heartRate ? .red : metricValueColor(for: value))
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(value)")
                        .font(.title3.weight(.black))
                        .monospacedDigit()
                        .foregroundStyle(metricValueColor(for: value))
                    Text(valueUnitLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: 14)
    }

    func metricValueColor(for value: Int) -> Color {
        switch metricMode {
        case .heartRate:
            return heartRateBandColor(for: value)
        case .stress:
            if value >= 70 { return .red }
            if value >= 40 { return .orange }
            return .green
        }
    }
}

private struct ChartInteractionOverlay: UIViewRepresentable {
    var onTap: (CGPoint) -> Void
    var onSwipeLeft: () -> Void
    var onSwipeRight: () -> Void

    func makeUIView(context: Context) -> PassThroughChartView {
        let view = PassThroughChartView()
        view.onTap = onTap
        view.onSwipeLeft = onSwipeLeft
        view.onSwipeRight = onSwipeRight
        return view
    }

    func updateUIView(_ uiView: PassThroughChartView, context: Context) {
        uiView.onTap = onTap
        uiView.onSwipeLeft = onSwipeLeft
        uiView.onSwipeRight = onSwipeRight
    }
}

private final class PassThroughChartView: UIView {
    var onTap: ((CGPoint) -> Void)?
    var onSwipeLeft: (() -> Void)?
    var onSwipeRight: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = true

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delaysTouchesBegan = false
        tap.delaysTouchesEnded = false
        addGestureRecognizer(tap)

        let swipeLeft = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipeLeft))
        swipeLeft.direction = .left
        swipeLeft.cancelsTouchesInView = false
        addGestureRecognizer(swipeLeft)

        let swipeRight = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipeRight))
        swipeRight.direction = .right
        swipeRight.cancelsTouchesInView = false
        addGestureRecognizer(swipeRight)

        tap.require(toFail: swipeLeft)
        tap.require(toFail: swipeRight)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func handleTap(_ gr: UITapGestureRecognizer) {
        let point = gr.location(in: self)
        onTap?(point)
    }

    @objc private func handleSwipeLeft() {
        onSwipeLeft?()
    }

    @objc private func handleSwipeRight() {
        onSwipeRight?()
    }
}

private struct MeasurementDetailView: View {
    let entry: HeartRateEntry
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // Compact inline heart rate + stress summary header
                        HStack(spacing: 12) {
                            HStack(alignment: .center, spacing: 8) {
                                Image(systemName: "heart.fill")
                                    .font(.title2.weight(.bold))
                                    .foregroundStyle(.red)
                                HStack(alignment: .firstTextBaseline, spacing: 4) {
                                    Text("\(entry.bpm)")
                                        .font(.system(size: 34, weight: .black, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(heartRateValueColor(for: entry.bpm))
                                    Text("BPM")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Spacer()

                            if let stress = entry.stressLevel {
                                let band = entry.stressEstimate?.band ?? StressBand(percentage: Double(stress))
                                let pctText: String = {
                                    if let estimate = entry.stressEstimate {
                                        return (estimate.percentage / 100).formatted(.percent.precision(.fractionLength(0...1)))
                                    }
                                    return (Double(stress) / 100).formatted(.percent.precision(.fractionLength(0)))
                                }()

                                HStack(spacing: 5) {
                                    Image(systemName: "brain.head.profile")
                                        .font(.caption.weight(.semibold))
                                    Text("\(band.rawValue) · \(pctText)")
                                        .font(.caption.weight(.semibold))
                                        .monospacedDigit()
                                }
                                .foregroundStyle(band.color)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(band.color.opacity(0.14), in: Capsule())
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .glassCard(cornerRadius: 16)

                        // Details card
                        VStack(alignment: .leading, spacing: 8) {
                            Text("DETAILS")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.leading, 4)

                            VStack(spacing: 0) {
                                detailRow(title: "Date", systemImage: "calendar") {
                                    Text(entry.date, format: .dateTime.month(.wide).day().year())
                                        .foregroundStyle(.secondary)
                                }
                                Divider().padding(.leading, 16)
                                detailRow(title: "Time", systemImage: "clock") {
                                    Text(entry.date, style: .time)
                                        .foregroundStyle(.secondary)
                                }
                                if let state = entry.activityState {
                                    Divider().padding(.leading, 16)
                                    detailRow(title: "Activity", systemImage: activityStateIcon(for: state)) {
                                        Text(state.displayName)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(activityStateColor(for: state))
                                    }
                                }
                            }
                            .glassCard(cornerRadius: 16)
                        }

                        // Stress Insights card
                        if let estimate = entry.stressEstimate {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("STRESS INSIGHTS")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 4)

                                StressExplanationView(
                                    estimate: estimate,
                                    explanation: entry.stressExplanation,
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
                            }
                        } else if let stress = entry.stressLevel {
                            let fallbackEstimate = StressEstimate(
                                probability: Double(stress) / 100.0,
                                baseline: 0.5,
                                contributions: []
                            )
                            VStack(alignment: .leading, spacing: 8) {
                                Text("STRESS INSIGHTS")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 4)

                                StressExplanationView(
                                    estimate: fallbackEstimate,
                                    explanation: entry.stressExplanation
                                )
                                .padding(16)
                                .glassCard(cornerRadius: 16)
                            }
                        } else if let explanation = entry.stressExplanation {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("SAVED EXPLANATION")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 4)

                                Text(explanation)
                                    .padding(16)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .glassCard(cornerRadius: 16)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
            .background(AppAmbientBackground())
            .navigationTitle("Measurement Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(.primary)
                    }
                    .tint(.primary)
                    .accessibilityLabel("Close")
                }
            }
        }
    }

    private func detailRow<Trailing: View>(title: String, systemImage: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
                .foregroundStyle(.primary)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func activityStateIcon(for state: MeasurementState) -> String {
        switch state {
        case .resting: return "bed.double.fill"
        case .activity: return "figure.run"
        case .recovery: return "heart.circle.fill"
        }
    }

    private func activityStateColor(for state: MeasurementState) -> Color {
        switch state {
        case .resting: return .blue
        case .activity: return .orange
        case .recovery: return .mint
        }
    }

    private func heartRateValueColor(for bpm: Int) -> Color {
        switch bpm {
        case 60...100: return .green
        case 50...59, 101...110: return .yellow
        default: return .red
        }
    }
}
