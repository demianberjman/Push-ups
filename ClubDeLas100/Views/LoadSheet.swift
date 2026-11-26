import SwiftUI

/// Cargar push-ups (o corregir una carga) de hoy o de ayer.
struct LoadSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let day: Int
    let entry: Entry?

    @State private var value = 0

    private var target: Int { store.target(store.me, day) }
    private var others: Int { store.total(store.me, day) - (entry?.count ?? 0) }
    private var left: Int { max(0, target - others) }

    private var subtitle: String {
        let prefix = day == store.today ? "Llevás" : "Ayer llevás"
        if entry != nil { return "Sin esta carga, \(prefix.lowercased()) \(others) de \(target)" }
        if left > 0 { return "\(prefix) \(others) de \(target) · te faltan \(left)" }
        return "\(prefix) \(others) de \(target) · ya completaste"
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text((entry == nil ? "Cargar push-ups" : "Editar carga").uppercased()).font(Theme.display(24))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").frame(width: 30, height: 30).background(Theme.card2).clipShape(Circle())
                }
                .accessibilityLabel("Cerrar")
            }
            Text(subtitle).foregroundStyle(Theme.mute)

            HStack(spacing: 22) {
                stepButton("minus") { value = max(0, value - 5) }
                TextField("0", text: Binding(
                    get: { value == 0 ? "" : String(value) },
                    set: { value = min(300, Int($0.filter(\.isNumber)) ?? 0) }))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(Theme.mono(60))
                    .frame(width: 140)
                    .accessibilityLabel("Cantidad de push-ups")
                stepButton("plus") { value = min(300, value + 5) }
            }

            HStack(spacing: 8) {
                ForEach([10, 25, 50], id: \.self) { n in
                    Button { value = min(300, value + n) } label: {
                        Text("+\(n)").font(.system(size: 16, weight: .bold))
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(Theme.card2).clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }

            if entry == nil && left > 0 {
                SecondaryButton(title: "Cargar las \(left) que me faltan") { save(left) }
            }
            PrimaryButton(title: value > 0 ? "Guardar \(value)" : "Guardar", enabled: value > 0) { save(value) }
            if let e = entry {
                Button {
                    store.deleteEntry(e)
                    dismiss()
                } label: {
                    Text("Borrar esta carga").font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.loss.opacity(0.6)))
                }
                .foregroundStyle(Theme.loss)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .foregroundStyle(Theme.text)
        .background(Color(hex: "#0B1C42").ignoresSafeArea())
        .onAppear { value = entry?.count ?? 0 }
    }

    private func stepButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 22, weight: .bold))
                .frame(width: 52, height: 52).background(Theme.card2).clipShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private func save(_ n: Int) {
        guard n > 0 else { return }
        if let e = entry { store.updateEntry(e, count: n) } else { store.addEntry(n, day: day) }
        dismiss()
    }
}
