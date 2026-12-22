import SwiftUI

/// A daily goal for minutes spent reading and watching, kept on this device.
enum ReadingGoal {
    static let key = "kura.dailyGoalMinutes"
    static let choices = [0, 10, 15, 20, 30, 45, 60, 90, 120]

    /// Minutes a day; 0 is no goal.
    static var minutes: Int {
        get { UserDefaults.standard.integer(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    /// Whether a day's reading and watching reach `goal` minutes.
    static func met(_ day: ReadingClock.Day, goal: Int) -> Bool {
        goal > 0 && day.total >= Double(goal) * 60
    }

    /// Days in a row that reached the goal, ending today, or yesterday while today isn't done yet.
    static func streak(in days: [ReadingClock.Day], goal: Int) -> Int {
        guard goal > 0 else { return 0 }
        var newestFirst = Array(days.reversed())
        if let today = newestFirst.first, !met(today, goal: goal) { newestFirst.removeFirst() }
        return newestFirst.prefix { met($0, goal: goal) }.count
    }
}

/// Statistics: the daily goal, today's progress toward it, and the streak.
struct ReadingGoalSection: View {
    @State private var clock = ReadingClock.shared
    @State private var goal = ReadingGoal.minutes

    var body: some View {
        let recent = clock.recent(366)
        let today = recent.last ?? ReadingClock.Day(id: "")
        Section {
            Picker("Daily Goal", selection: $goal) {
                ForEach(ReadingGoal.choices, id: \.self) { minutes in
                    if minutes == 0 {
                        Text("None").tag(minutes)
                    } else {
                        Text("\(minutes) min").tag(minutes)
                    }
                }
            }
            if goal > 0 {
                let done = Int(today.total / 60)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Today")
                        Spacer()
                        Text("\(min(done, 9_999)) of \(goal) min")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    ProgressView(value: min(today.total / (Double(goal) * 60), 1))
                        .tint(ReadingGoal.met(today, goal: goal) ? Color.green : Color.nobuAccent)
                }
                .accessibilityElement(children: .combine)
                LabeledContent("Streak", value: String(localized: "\(ReadingGoal.streak(in: recent, goal: goal)) days"))
                LabeledContent(
                    "Goal Met, Last 30 Days",
                    value: recent.suffix(30).filter { ReadingGoal.met($0, goal: goal) }.count.formatted()
                )
            }
        } header: {
            Text("Daily Goal")
        } footer: {
            Text("Time reading and watching counts toward it. The streak is the days in a row that reached it.")
        }
        .onChange(of: goal) { _, minutes in ReadingGoal.minutes = minutes }
    }
}
