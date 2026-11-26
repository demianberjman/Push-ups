import SwiftUI

/// Armado inicial: crear el equipo (club, nombre, objetivo, invitación) o unirse con el link.
struct OnboardingView: View {
    @EnvironmentObject var store: AppStore

    enum Step { case welcome, club, profile, start, invite, notifications, waitingInvite }

    @State private var step: Step = .welcome
    @State private var club = "boc"
    @State private var name = ""
    @State private var target = 100
    @State private var start = OnboardingView.nextMonday()
    @State private var inviteURL: URL?

    var body: some View {
        ZStack {
            Theme.navy.ignoresSafeArea()
            if store.role == .guest {
                GuestSetupView()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        content
                    }
                    .padding(20)
                    .padding(.top, 30)
                }
            }
        }
        .foregroundStyle(Theme.text)
        .onAppear {
            if store.role == .owner, store.team != nil { step = .invite }
        }
        .task(id: step) {
            if step == .invite { await loadInvite() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .welcome:
            Text("CLUB DE LAS 100").font(Theme.display(54)).foregroundStyle(Theme.gold)
            Text("Un partido por día entre los dos. Cada uno que completa sus push-ups mete un gol para el equipo.")
                .font(.system(size: 18)).foregroundStyle(Theme.mute)
            Spacer(minLength: 30)
            PrimaryButton(title: "Crear equipo") { step = .club }
            SecondaryButton(title: "Me mandaron una invitación") { step = .waitingInvite }

        case .waitingInvite:
            StepTitle(text: "Unirte a un equipo")
            Text("Abrí el link que te mandaron por WhatsApp desde este iPhone. La app se abre sola y te suma al equipo.")
                .font(.system(size: 17)).foregroundStyle(Theme.mute)
            Text("Si el link no abre la app, revisá que tengas iCloud activado en Ajustes del iPhone.")
                .font(.system(size: 15)).foregroundStyle(Theme.mute)
            SecondaryButton(title: "Volver") { step = .welcome }

        case .club:
            StepTitle(text: "¿De qué club son?")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(Teams.liga) { t in
                    Button { club = t.id } label: {
                        HStack(spacing: 10) {
                            CrestView(team: t.id, size: 26)
                            Text(t.name).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(club == t.id ? Theme.gold.opacity(0.2) : Theme.card)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(club == t.id ? Theme.gold : .clear, lineWidth: 2))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
            PrimaryButton(title: "Seguir") { step = .profile }

        case .profile:
            StepTitle(text: "Tus datos")
            ProfileFields(name: $name, target: $target)
            PrimaryButton(title: "Seguir", enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty) { step = .start }
            SecondaryButton(title: "Volver") { step = .club }

        case .start:
            StepTitle(text: "¿Cuándo arrancan?")
            Text("Conviene un lunes: así la primera noche de Copa es el martes.")
                .foregroundStyle(Theme.mute)
            DatePicker("Primer día", selection: $start, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                .datePickerStyle(.graphical)
                .tint(Theme.gold)
                .environment(\.locale, Locale(identifier: "es_AR"))
                .card()
            PrimaryButton(title: "Crear equipo") {
                Task {
                    if let url = await store.createTeam(club: club, name: name, target: target, start: start) {
                        inviteURL = url
                        step = .invite
                    }
                }
            }
            SecondaryButton(title: "Volver") { step = .profile }

        case .invite:
            StepTitle(text: "Invitá al otro jugador")
            HStack(spacing: 12) {
                CrestView(team: store.club, size: 44)
                VStack(alignment: .leading) {
                    Text(store.clubName).font(Theme.display(26))
                    Text("Arranca el \(DayFormat.long.string(from: store.startDate ?? Date()))").foregroundStyle(Theme.mute)
                }
            }
            .card()
            Text("Mandale el link por WhatsApp. Lo tiene que abrir desde su iPhone, con la app ya instalada.")
                .foregroundStyle(Theme.mute)
            if let url = inviteURL {
                ShareLink(item: url, message: Text("Sumate a nuestro equipo en Club de las 100:")) {
                    Text("MANDAR INVITACIÓN")
                        .font(Theme.display(20))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Theme.gold)
                        .foregroundStyle(Theme.goldInk)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            } else {
                ProgressView().tint(Theme.gold)
            }
            SecondaryButton(title: "Ya la mandé, seguir") { step = .notifications }

        case .notifications:
            NotificationsStep()
        }
    }

    static func nextMonday() -> Date {
        let cal = Calendar.current
        var d = cal.startOfDay(for: Date())
        repeat { d = cal.date(byAdding: .day, value: 1, to: d) ?? d } while cal.component(.weekday, from: d) != 2
        return d
    }
}

extension OnboardingView {
    func loadInvite() async {
        if inviteURL == nil { inviteURL = await store.shareURL() }
    }
}

struct StepTitle: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(Theme.display(36)).foregroundStyle(Theme.text)
    }
}

struct ProfileFields: View {
    @Binding var name: String
    @Binding var target: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tu nombre").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.mute)
            TextField("Por ejemplo, Papá", text: $name)
                .textInputAutocapitalization(.words)
                .font(.system(size: 18, weight: .semibold))
                .padding(12)
                .background(Theme.navy)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Objetivo por día").font(.system(size: 15, weight: .semibold))
                    Text("Entre 10 y 100").font(.system(size: 12)).foregroundStyle(Theme.mute)
                }
                Spacer()
                TargetStepper(value: $target)
            }
        }
        .card()
    }
}

struct TargetStepper: View {
    @Binding var value: Int
    var body: some View {
        HStack(spacing: 14) {
            Button { value = max(10, value - 5) } label: { Image(systemName: "minus").frame(width: 34, height: 34).background(Theme.navy).clipShape(Circle()) }
            Text("\(value)").font(Theme.mono(24)).frame(minWidth: 48)
            Button { value = min(100, value + 5) } label: { Image(systemName: "plus").frame(width: 34, height: 34).background(Theme.navy).clipShape(Circle()) }
        }
        .buttonStyle(.borderless)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Objetivo por día")
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: value = min(100, value + 5)
            case .decrement: value = max(10, value - 5)
            @unknown default: break
            }
        }
    }
}

struct NotificationsStep: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            StepTitle(text: "Avisos")
            Text("La app te avisa cuando el otro mete su gol y te recuerda a las 20:00 y a las 23:00 si todavía no completaste. Los horarios se cambian en Ajustes.")
                .foregroundStyle(Theme.mute)
            PrimaryButton(title: "Activar avisos") {
                Task {
                    _ = await Reminders.requestPermission()
                    store.finishOnboarding()
                }
            }
            SecondaryButton(title: "Ahora no") { store.finishOnboarding() }
        }
    }
}

/// El invitado entra con el link: pone su nombre y objetivo.
struct GuestSetupView: View {
    @EnvironmentObject var store: AppStore
    @State private var name = ""
    @State private var target = 50
    @State private var saved = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if store.team == nil {
                    StepTitle(text: "Conectando…")
                    Text("Estamos trayendo el equipo desde iCloud.").foregroundStyle(Theme.mute)
                    ProgressView().tint(Theme.gold)
                    SecondaryButton(title: "Reintentar") { Task { await store.refresh() } }
                } else if !saved {
                    StepTitle(text: "Te sumás a \(store.clubName)")
                    HStack(spacing: 12) {
                        CrestView(team: store.club, size: 44)
                        VStack(alignment: .leading) {
                            Text("Equipo de \(store.name(.owner))").font(.system(size: 17, weight: .semibold))
                            Text("Arranca el \(DayFormat.long.string(from: store.startDate ?? Date()))").foregroundStyle(Theme.mute)
                        }
                    }
                    .card()
                    ProfileFields(name: $name, target: $target)
                    PrimaryButton(title: "Unirme", enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty) {
                        store.saveGuest(name: name, target: target)
                        saved = true
                    }
                } else {
                    NotificationsStep()
                }
            }
            .padding(20)
            .padding(.top, 30)
        }
        .foregroundStyle(Theme.text)
        .task { if store.team == nil { await store.refresh() } }
    }
}
