import EvictCore
import SwiftUI

struct RootView: View {
    let engine: Engine
    @State private var bailing = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let phase = engine.ledger.active?.session.phase(at: context.date)
            Group {
                switch phase {
                case .guiding, .terror:
                    MorningView(engine: engine, session: engine.ledger.active!.session, now: context.date) {
                        bailing = true
                    }
                default:
                    EveningView(engine: engine, now: context.date) { bailing = true }
                }
            }
        }
        .sheet(isPresented: $bailing) { BailView(engine: engine) }
    }
}

/// The running morning: a clock, and the only two ways to stop it.
struct MorningView: View {
    let engine: Engine
    let session: Session
    let now: Date
    let bail: () -> Void
    @State private var checking = false
    @State private var wrongCode = false

    private var late: Bool { now >= session.deadline }

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Text(late ? "You are late by" : "Out the door in").font(.title3).opacity(0.8)
            Text(clock).font(.system(size: 84, weight: .heavy, design: .rounded)).monospacedDigit()
                .minimumScaleFactor(0.5).lineLimit(1)
            Text(late ? "It stops on the street." : "Deadline \(session.deadline.formatted(date: .omitted, time: .shortened))")
                .font(.title3)
            if session.awaitsScan(at: now) { scanner }
            Spacer()
            VStack(spacing: 6) {
                Label(engine.descended ? "You're down. Keep walking." : "Not down yet",
                      systemImage: engine.descended ? "checkmark.circle.fill" : "circle")
                Text(position).foregroundStyle(.white.opacity(0.7))
                if checking { Text("Checking. Stand under open sky for 20 seconds.") }
            }
            .font(.callout)
            Button {
                checking = true
                engine.claimOutside()
            } label: {
                Text("I'm outside").font(.title2.bold()).frame(maxWidth: .infinity).padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent).tint(.white).foregroundStyle(.black)
            if engine.ledger.rehearsal != nil {
                Button("End rehearsal") { engine.endRehearsal() }
            } else {
                Button("Emergency exit", action: bail)
            }
        }
        .foregroundStyle(.white)
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(late ? Color(red: 0.75, green: 0.05, blue: 0.08) : Color(red: 0.08, green: 0.12, blue: 0.2))
    }

    private var scanner: some View {
        VStack(spacing: 10) {
            Text("The alarm comes back until you scan your code.").font(.headline)
            CodeScanner { wrongCode = !engine.scan($0) }
                .frame(height: 240).clipShape(.rect(cornerRadius: 20))
            if wrongCode { Text("Wrong code.") }
        }
        .multilineTextAlignment(.center)
    }

    private var clock: String {
        let seconds = Int(abs(session.deadline.timeIntervalSince(now)))
        let (h, m, s) = (seconds / 3600, seconds / 60 % 60, seconds % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    private var position: String {
        guard engine.watching else { return "Sensors are off" }
        guard let distance = engine.distance, let accuracy = engine.accuracy else { return "Waiting for GPS" }
        return "\(Int(distance)) m from home, ± \(Int(accuracy)) m"
    }
}

/// Everything outside a running morning: tomorrow's plan, setup and history.
struct EveningView: View {
    let engine: Engine
    let now: Date
    let bail: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                if !engine.isSetUp { SetupSection(engine: engine) }
                armed
                PlanSection(engine: engine, locked: engine.tomorrowIsLocked)
                CodeSection(engine: engine)
                if engine.isSetUp { SetupSection(engine: engine) }
                history
            }
            .navigationTitle("Evict")
        }
    }

    @ViewBuilder private var armed: some View {
        Section("Next") {
            if let session = engine.ledger.active?.session {
                LabeledContent(session.wakeAt.formatted(.dateTime.weekday(.wide).day().month()),
                               value: "\(time(session.wakeAt)), out by \(time(session.deadline))")
                LabeledContent("Alarms queued in iOS", value: "\(engine.armedAlarms)")
                if engine.ledger.rehearsal != nil {
                    Button("End rehearsal") { engine.endRehearsal() }
                } else if engine.canBail {
                    Text("Locked in.")
                    Button("Emergency exit", role: .destructive, action: bail)
                } else {
                    Button("Rehearse now: alarm in 1 min, deadline in 3") { engine.rehearse() }
                }
            } else {
                Text("Nothing is armed.")
            }
            if !engine.isSetUp {
                Label("Finish Setup first, or it won't work.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            } else if let problem = engine.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
        }
    }

    @ViewBuilder private var history: some View {
        let records = engine.ledger.history.suffix(14).reversed()
        if !records.isEmpty {
            Section("History") {
                ForEach(Array(records), id: \.day) { record in
                    LabeledContent(record.day.description, value: summary(record))
                }
            }
        }
    }

    private func summary(_ record: MorningRecord) -> String {
        switch record.outcome {
        case .exited:
            let late = Int((record.minutesLate ?? 0).rounded())
            return late > 0 ? "Out, \(late) min late" : "Out, \(-late) min early"
        case .bailed(_, let reason): return "Bailed: \(reason)"
        case nil: return "Never left"
        }
    }

    private func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
}

struct PlanSection: View {
    let engine: Engine
    let locked: Bool
    @State private var wake = Self.today(7, 30)
    @State private var deadline = Self.today(9, 0)
    @State private var message: String?

    var body: some View {
        Section {
            Group {
                DatePicker("Alarm", selection: $wake, displayedComponents: .hourAndMinute)
                DatePicker("Out by", selection: $deadline, displayedComponents: .hourAndMinute)
                Button("Set tomorrow") { save() }
                Button("Skip tomorrow") { message = engine.plan(.skip, for: engine.tomorrow) ?? "Tomorrow is off." }
                Picker("Decide by", selection: lock) {
                    ForEach(PlanBook.lockChoices, id: \.self) { Text(lockTime($0)).tag($0) }
                }
            }
            .disabled(locked)
            if let message { Text(message).foregroundStyle(.secondary) }
        } header: {
            Text("Tomorrow, \(engine.tomorrow.start(in: .current).formatted(.dateTime.weekday(.wide)))")
        } footer: {
            Text(locked
                ? "The decision time has passed. Tomorrow and the decision time are locked until midnight."
                : "Free to change until \(lockTime(lock.wrappedValue)). Reminders come 3 hours and 30 minutes before. If you don't touch it, the last morning repeats.")
        }
        .onAppear(perform: load)
    }

    private var lock: Binding<Int> {
        Binding { engine.ledger.plans.lockMinutesBeforeMidnight } set: {
            message = engine.setLock(minutesBeforeMidnight: $0)
        }
    }

    private func lockTime(_ minutesBeforeMidnight: Int) -> String {
        guard minutesBeforeMidnight > 0 else { return "midnight" }
        let minutes = 24 * 60 - minutesBeforeMidnight
        return Self.today(minutes / 60, minutes % 60).formatted(date: .omitted, time: .shortened)
    }

    private func save() {
        do { message = engine.plan(.morning(try MorningTimes(wake: clock(wake), deadline: clock(deadline))), for: engine.tomorrow) ?? "Set." }
        catch { message = "The deadline must be after the alarm." }
    }

    private func load() {
        guard case .morning(let times) = engine.ledger.plans.plan(for: engine.tomorrow) else { return }
        wake = Self.today(times.wake.hour, times.wake.minute)
        deadline = Self.today(times.deadline.hour, times.deadline.minute)
    }

    private func clock(_ date: Date) -> ClockTime {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return ClockTime(hour: c.hour!, minute: c.minute!)
    }

    private static func today(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now)!
    }
}

/// Chooses the code that stops the wake alarm.
struct CodeSection: View {
    let engine: Engine
    @State private var scanning = false
    @State private var message: String?

    private var isSet: Bool { engine.ledger.wakeCode != nil }

    var body: some View {
        Section {
            Button(isSet ? "Change the code" : "Scan a code to use") { scanning = true }
            if isSet {
                Button("Remove the code", role: .destructive) { message = engine.setWakeCode(nil) ?? "Removed." }
            }
            if let message { Text(message).foregroundStyle(.secondary) }
        } header: {
            Text("Wake-up code")
        } footer: {
            Text(isSet
                ? "The wake alarm comes back every minute until you scan this code."
                : "Pick any QR code or barcode away from the bed, such as a shampoo bottle. Without one, the wake alarm rings once.")
        }
        .sheet(isPresented: $scanning) {
            NavigationStack {
                CodeScanner { code in
                    guard scanning else { return }
                    scanning = false
                    message = engine.setWakeCode(code) ?? "Saved. Try it with a rehearsal."
                }
                .navigationTitle("Scan the code")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Cancel") { scanning = false } }
            }
        }
    }
}

struct SetupSection: View {
    let engine: Engine
    @State private var homeMessage: String?
    @State private var busy = false

    var body: some View {
        Section("Setup") {
            row("Alarms", done: engine.alarmsAllowed) { await engine.allowAlarms() }
            row("Notifications", done: engine.notificationsAllowed) { await engine.allowNotifications() }
            row(engine.locationStatus == .authorizedWhenInUse ? "Location: now choose Always" : "Location: Always",
                done: engine.locationStatus == .authorizedAlways) { await engine.allowLocation() }
            row("Motion", done: engine.motionAllowed) { await engine.allowMotion() }
            row(busy ? "Finding home…" : "I'm at home now", done: engine.state.home != nil) {
                busy = true
                homeMessage = await engine.setHome()
                busy = false
            }
            if let homeMessage { Text(homeMessage).foregroundStyle(.secondary) }
            if let expires = Install.expires {
                LabeledContent("Install works until", value: expires.formatted(date: .abbreviated, time: .shortened))
            }
        }
    }

    private func row(_ title: String, done: Bool, action: @escaping @MainActor () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(done ? .green : .orange)
            }
        }
        .disabled(busy)
    }
}

/// The emergency exit. Leaving the app restarts the wait.
struct BailView: View {
    let engine: Engine
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var bail = BailOut(startedAt: .now, wait: Engine.bailWait)
    @State private var sentence = ""
    @State private var reason = ""

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let left = bail.secondsLeft(at: context.date)
                Form {
                    Section {
                        if left > 0 {
                            Text("\(left) s").font(.largeTitle.bold()).monospacedDigit()
                            Text("Keep Evict open. Leaving starts the wait again. The alarms go on.")
                        } else {
                            Text("Type this exactly:")
                            Text(BailOut.sentence).bold()
                            TextField("The sentence", text: $sentence, axis: .vertical)
                                .autocorrectionDisabled().textInputAutocapitalization(.never)
                            TextField("Why?", text: $reason, axis: .vertical)
                        }
                    }
                    if left == 0 {
                        Button("Turn everything off for today", role: .destructive) {
                            engine.bail(reason: reason)
                            dismiss()
                        }
                        .disabled(!bail.accepts(sentence: sentence, reason: reason, at: context.date))
                    }
                }
            }
            .navigationTitle("Emergency exit")
            .toolbar { Button("Never mind") { dismiss() } }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { bail = BailOut(startedAt: .now, wait: Engine.bailWait) }
        }
        .onChange(of: engine.canBail) { _, can in if !can { dismiss() } }
        // Auto-lock would put the app in the background and restart the wait.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}
