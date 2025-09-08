import SwiftUI
import StripePaymentSheet
import StripePayments

struct StripePaymentMethodSheet: View {
    @ObservedObject var billingService: BillingService
    @Environment(\.dismiss) private var dismiss
    @State private var paymentSheet: PaymentSheet?
    @State private var paymentResult: PaymentSheetResult?
    @State private var isLoading = false
    @State private var errorMessage: String?
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                Text("Add Payment Method")
                    .font(.title2)
                    .fontWeight(.bold)
                    .padding(.top)
                
                Text("Add a credit or debit card to your account for automatic billing.")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                
                if isLoading {
                    ProgressView("Setting up payment...")
                        .progressViewStyle(CircularProgressViewStyle())
                        .frame(height: 100)
                } else if let paymentSheet = paymentSheet {
                    PaymentMethodForm(
                        paymentSheet: paymentSheet,
                        onCompletion: handlePaymentResult
                    )
                } else {
                    Button("Setup Payment Method") {
                        Task {
                            await setupPaymentSheet()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .padding()
                }
                
                if let errorMessage = errorMessage {
                    Text(errorMessage)
                        .foregroundColor(.red)
                        .font(.caption)
                        .padding()
                        .background(Color.red.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                
                Spacer()
            }
            .padding()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            Task {
                await setupPaymentSheet()
            }
        }
    }
    
    private func setupPaymentSheet() async {
        isLoading = true
        errorMessage = nil
        
        do {
            let clientSecret = try await billingService.setupPaymentMethod()
            
            await MainActor.run {
                var configuration = PaymentSheet.Configuration()
                configuration.merchantDisplayName = "Glaiceon File Archive"
                configuration.savePaymentMethodOptInBehavior = .requiresOptIn
                
                paymentSheet = PaymentSheet(
                    setupIntentClientSecret: clientSecret,
                    configuration: configuration
                )
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
            }
        }
        
        isLoading = false
    }
    
    private func handlePaymentResult(_ result: PaymentSheetResult) {
        switch result {
        case .completed:
            // Payment method was successfully added
            Task {
                await billingService.loadBillingInfo()
            }
            dismiss()
            
        case .canceled:
            // User canceled
            break
            
        case .failed(let error):
            errorMessage = error.localizedDescription
        }
    }
}

struct PaymentMethodForm: UIViewControllerRepresentable {
    let paymentSheet: PaymentSheet
    let onCompletion: (PaymentSheetResult) -> Void
    
    func makeUIViewController(context: Context) -> UIViewController {
        let viewController = UIViewController()
        return viewController
    }
    
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        // Present the payment sheet
        DispatchQueue.main.async {
            paymentSheet.present(from: uiViewController) { result in
                onCompletion(result)
            }
        }
    }
}

// MARK: - Stripe Configuration Helper
class StripeConfiguration {
    static func configure() {
        StripeAPI.defaultPublishableKey = ConfigurationManager.shared.stripePublishableKey
    }
}
