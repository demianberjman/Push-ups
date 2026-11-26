import SwiftUI

struct RootView: View {
    @EnvironmentObject var store: AppStore
    private let timer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            if store.local.onboarded {
                MainTabView()
            } else {
                OnboardingView()
            }
            if store.busy {
                Color.black.opacity(0.45).ignoresSafeArea()
                ProgressView().tint(Theme.gold).scaleEffect(1.4)
            }
        }
        .onReceive(timer) { _ in store.tick() }
        .task { await store.refresh() }
        .alert("Algo salió mal", isPresented: Binding(get: { store.errorText != nil && !store.local.onboarded },
                                                       set: { if !$0 { store.errorText = nil } })) {
            Button("Entendido", role: .cancel) { store.errorText = nil }
        } message: {
            Text(store.errorText ?? "")
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject var store: AppStore
    @State private var tab = UserDefaults.standard.string(forKey: "tab") ?? "hoy"

    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $tab) {
                HoyView()
                    .tabItem { Label("Hoy", systemImage: "soccerball") }
                    .tag("hoy")
                LigaView()
                    .tabItem { Label("Liga", systemImage: "list.number") }
                    .tag("liga")
                CopaView()
                    .tabItem { Label("Copa", systemImage: "trophy") }
                    .tag("copa")
                ProgresoView()
                    .tabItem { Label("Progreso", systemImage: "chart.bar") }
                    .tag("prog")
            }
            .tint(Theme.gold)

            if let c = store.celebration {
                GoalOverlay(celebration: c)
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { store.celebration = nil }
                    }
            }
            if let b = store.banner {
                BannerView(text: b)
                    .padding(.horizontal, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { withAnimation { store.banner = nil } }
                    }
            }
        }
        .animation(.spring(duration: 0.35), value: store.banner)
        .sheet(item: $store.resultToShow) { item in
            ResultView(item: item)
                .presentationDetents([.large])
        }
    }
}

struct GoalOverlay: View {
    let celebration: Celebration
    @State private var shown = false

    var body: some View {
        ZStack {
            RadialGradient(colors: [Theme.gold.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: 260)
                .ignoresSafeArea()
            VStack(spacing: 6) {
                Text("GOL")
                    .font(Theme.display(110))
                    .foregroundStyle(Theme.gold)
                    .shadow(color: .black.opacity(0.5), radius: 20, y: 6)
                Text("de \(celebration.who) · \(celebration.line)")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.text)
            }
            .scaleEffect(shown ? 1 : 0.8)
            .opacity(shown ? 1 : 0)
        }
        .allowsHitTesting(false)
        .onAppear { withAnimation(.spring(duration: 0.35)) { shown = true } }
        .sensoryFeedback(.success, trigger: shown)
    }
}

struct BannerView: View {
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            Text("100")
                .font(Theme.display(15))
                .foregroundStyle(Theme.gold)
                .frame(width: 34, height: 34)
                .background(Theme.navy)
                .clipShape(RoundedRectangle(cornerRadius: 9))
            Text(text)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(hex: "#0E1830"))
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color(hex: "#EBF0FA").opacity(0.95))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
    }
}
