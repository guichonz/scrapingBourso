import SwiftUI
import SwiftSoup

// --- COMPOSANT DE CONTROLE PROGRESSIF ---
struct PreciseValueControl: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let color: Color
    let format: String

    @State private var lastDragValue: CGFloat = 0
    @GestureState private var isDragging: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.caption).foregroundColor(.secondary)
                Spacer()
                Text(String(format: format, value) + " €")
                    .font(.system(.body, design: .monospaced)).bold().foregroundColor(color)
            }
            
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(isDragging ? color.opacity(0.2) : color.opacity(0.1))
                    .frame(height: 50)
                
                VStack(spacing: 2) {
                    Text("Glissez pour ajuster")
                        .font(.system(size: 9, weight: .bold))
                    Text("Lent = Précis | Rapide = Puissant")
                        .font(.system(size: 8, weight: .light))
                }
                .textCase(.uppercase)
                .foregroundColor(color.opacity(0.6))
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isDragging) { _, state, _ in state = true }
                    .onChanged { gesture in
                        let delta = gesture.translation.width - lastDragValue
                        lastDragValue = gesture.translation.width
                        
                        let velocity = abs(gesture.velocity.width)
                        let accelFactor = velocity < 100 ? 1.0 : pow(velocity / 100, 1.5)
                        
                        let sensitivity = 0.2
                        let change = Double(delta) * sensitivity * step * accelFactor
                        
                        let newValue = value + change
                        value = max(range.lowerBound, min(range.upperBound, newValue))
                    }
                    .onEnded { _ in
                        lastDragValue = 0
                        value = (value / step).rounded() * step
                    }
            )
        }
        .padding(.vertical, 4)
    }
}

struct ContentView: View {
    // --- PERSISTANCE DES DONNÉES (Sauvegarde locale automatique) ---
    @AppStorage("totalBudget") private var totalBudget: Double = 5000.0
    @AppStorage("purchasePrice") private var purchasePrice: Double = 70.0
    @AppStorage("targetProfitValue") private var targetProfitValue: Double = 1000.0
    @AppStorage("includeFees") private var includeFees: Bool = true
    
    // --- ÉTATS TEMPORAIRES (Non sauvegardés) ---
    @State private var currentPrice: Double = 0.0
    @State private var isFetching: Bool = false
    @State private var hasInitializedPrice: Bool = false

    let feeRate = 0.005
    let ttfRate = 0.003

    // --- LOGIQUE MÉTIER ---
    private var calculatedShareCount: Int {
        guard purchasePrice > 0 else { return 0 }
        return Int(floor(totalBudget / purchasePrice))
    }

    private var grossPurchaseAmount: Double {
        return Double(calculatedShareCount) * purchasePrice
    }

    var entryCosts: (courtage: Double, ttf: Double, totalAchat: Double) {
        let courtage = includeFees ? grossPurchaseAmount * feeRate : 0.0
        let ttf = includeFees ? grossPurchaseAmount * ttfRate : 0.0
        return (courtage, ttf, grossPurchaseAmount + courtage + ttf)
    }

    var targetResaleUnitPrice: Double {
        let n = Double(calculatedShareCount)
        guard n > 0 else { return 0.0 }
        if includeFees {
            return (entryCosts.totalAchat + targetProfitValue) / (n * (1 - feeRate))
        } else {
            return (grossPurchaseAmount + targetProfitValue) / n
        }
    }

    var exitCosts: (brut: Double, courtage: Double, net: Double) {
        let n = Double(calculatedShareCount)
        let montantBrut = n * targetResaleUnitPrice
        let courtage = includeFees ? montantBrut * feeRate : 0.0
        return (montantBrut, courtage, montantBrut - courtage)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("1. Simulation Achat")) {
                    HStack(alignment: .top) {
                        PreciseValueControl(label: "Budget", value: $totalBudget, range: 100...200000, step: 10, color: .blue, format: "%.0f")
                        Divider().padding(.horizontal, 8)
                        VStack(spacing: 8) {
                            Text("Frais").font(.caption2).foregroundColor(.secondary)
                            Toggle("", isOn: $includeFees).labelsHidden()
                        }.padding(.top, 4)
                    }
                    PreciseValueControl(label: "Prix d'achat visé", value: $purchasePrice, range: 0.1...2000, step: 0.01, color: .orange, format: "%.2f")
                }

                Section(header: Text("2. Objectif de gain")) {
                    PreciseValueControl(label: "Bénéfice net", value: $targetProfitValue, range: -10000...100000, step: 5, color: .green, format: "%.0f")
                }

                Section(header: Text("3. Résultat & Marché")) {
                    VStack(alignment: .center, spacing: 15) {
                        VStack(spacing: 4) {
                            Text("COURS DE REVENTE CIBLE").font(.caption2).bold().foregroundColor(.secondary)
                            Text("\(String(format: "%.2f", targetResaleUnitPrice)) €")
                                .font(.system(size: 44, weight: .black, design: .rounded))
                        }
                        HStack(spacing: 15) {
                            VStack {
                                Text("MARCHÉ").font(.caption2).foregroundColor(.secondary)
                                if isFetching { ProgressView().scaleEffect(0.8) }
                                else { Text("\(String(format: "%.2f", currentPrice)) €").bold() }
                            }
                            Divider().frame(height: 30)
                            VStack {
                                Text("HAUSSE").font(.caption2).foregroundColor(.secondary)
                                let evolution = (targetResaleUnitPrice / purchasePrice - 1) * 100
                                Text("\(String(format: "%.2f", evolution))%").bold().foregroundColor(.orange)
                            }
                        }
                        .padding(10).background(Color.secondary.opacity(0.1)).cornerRadius(10)
                        
                        Text("Actions : \(calculatedShareCount)")
                            .font(.caption2).foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                }

                if includeFees {
                    Section(header: Text("4. Détail des frais")) {
                        LabeledContent("Frais Entrée", value: "-\(String(format: "%.2f", entryCosts.courtage + entryCosts.ttf)) €").foregroundColor(.red).font(.caption)
                        LabeledContent("Frais Sortie", value: "-\(String(format: "%.2f", exitCosts.courtage)) €").foregroundColor(.red).font(.caption)
                    }
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { Task { await scrapePrice() } }) {
                        Image(systemName: "arrow.clockwise.circle.fill").font(.title3)
                    }
                }
            }
            .onAppear { Task { await scrapePrice() } }
        }
    }

    func scrapePrice() async {
        await MainActor.run { isFetching = true }
        let url = URL(string: "https://www.boursorama.com/cours/1rPBNP/")!
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let doc = try SwiftSoup.parse(String(data: data, encoding: .utf8) ?? "")
            if let priceSpan = try doc.select("span.c-instrument--last").first() {
                let cleaned = try priceSpan.text().replacingOccurrences(of: "[^0-9.,]", with: "", options: .regularExpression).replacingOccurrences(of: ",", with: ".")
                if let price = Double(cleaned) {
                    await MainActor.run {
                        self.currentPrice = price
                        // On n'écrase le prix d'achat que la TOUTE première fois (si jamais ouvert)
                        if !hasInitializedPrice && purchasePrice == 70.0 {
                            self.purchasePrice = price
                            self.hasInitializedPrice = true
                        }
                        self.isFetching = false
                    }
                }
            }
        } catch { await MainActor.run { isFetching = false } }
    }
}
