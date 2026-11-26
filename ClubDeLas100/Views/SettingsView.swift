import SwiftUI

/// Ajustes: cada uno cambia lo suyo (nombre, objetivo, horarios de aviso).
struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var target = 100
    @State private var first = Date()
    @State private var second = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Tu nombre", text: $name)
                        .textInputAutocapitalization(.words)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Objetivo por día")
                            Text(changeNote).font(.system(size: 12)).foregroundStyle(Theme.mute)
                        }
                        Spacer()
                        TargetStepper(value: $target)
                    }
                } header: {
                    Text("Tus datos")
                } footer: {
                    Text("El objetivo va de 10 a 100. Un cambio arranca al día siguiente, para no cambiar las reglas en medio de un partido.")
                }

                Section("Recordatorios") {
                    DatePicker("Primer aviso", selection: $first, displayedComponents: .hourAndMinute)
                    DatePicker("Último aviso", selection: $second, displayedComponents: .hourAndMinute)
                }

                Section("Equipo") {
                    HStack(spacing: 10) {
                        CrestView(team: store.club, size: 24)
                        Text(store.clubName)
                        Spacer()
                        Text("Arrancó el \(DayFormat.short.string(from: store.startDate ?? Date()))").foregroundStyle(Theme.mute)
                    }
                    LabeledContent(store.name(.owner), value: "\(store.target(.owner, max(0, store.today))) por día")
                    LabeledContent(store.guestJoined ? store.name(.guest) : "Invitado", value: store.guestJoined ? "\(store.target(.guest, max(0, store.today))) por día" : "todavía no se unió")
                    if store.me == .owner { InviteButton() }
                    LabeledContent("Comodín del mes", value: store.comodinAvailable ? "disponible" : "ya usado")
                }
            }
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Guardar") { save() }.bold() }
            }
        }
        .tint(Theme.gold)
        .onAppear(perform: load)
    }

    private var currentTarget: Int { store.target(store.me, max(0, store.today)) }

    private var changeNote: String {
        target == currentTarget ? "Hoy: \(currentTarget)" : "Hoy sigue en \(currentTarget). Desde mañana: \(target)."
    }

    private func load() {
        name = store.name(store.me)
        let pending = store.member(store.me)?.pendingTarget(after: store.today)?.value
        target = pending ?? currentTarget
        let mins = store.local.reminders
        first = date(fromMinutes: mins.first ?? 20 * 60)
        second = date(fromMinutes: mins.count > 1 ? mins[1] : 23 * 60)
    }

    private func save() {
        if name != store.name(store.me) { store.updateMyName(name) }
        store.updateMyTarget(target)
        store.updateReminders([minutes(first), minutes(second)])
        dismiss()
    }

    private func date(fromMinutes m: Int) -> Date {
        Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
    }

    private func minutes(_ d: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}
