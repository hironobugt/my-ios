import SwiftUI

struct PaymentMethodSheet: View {
    @ObservedObject var billingService: BillingService
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        StripePaymentMethodSheet(billingService: billingService)
    }
}

// MARK: - Stripe Card Element Simulation
struct StripeCardElementView: View {
    let onSuccess: (String) -> Void
    let onError: (String) -> Void
    
    @State private var cardNumber = ""
    @State private var expiryDate = ""
    @State private var cvc = ""
    @State private var cardholderName = ""
    @State private var isProcessing = false
    
    var body: some View {
        VStack(spacing: 16) {
            // Note: In a real implementation, you would use Stripe's iOS SDK
            // This is a simplified form for demonstration
            
            VStack(alignment: .leading, spacing: 8) {
                Text("Cardholder Name")
                    .font(.caption)
                    .foregroundColor(.secondary)
                TextField("John Doe", text: $cardholderName)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
            }
            
            VStack(alignment: .leading, spacing: 8) {
                Text("Card Number")
                    .font(.caption)
                    .foregroundColor(.secondary)
                TextField("1234 5678 9012 3456", text: $cardNumber)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .keyboardType(.numberPad)
                    .onChange(of: cardNumber) { _, newValue in
                        cardNumber = formatCardNumber(newValue)
                    }
            }
            
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Expiry Date")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField("MM/YY", text: $expiryDate)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .keyboardType(.numberPad)
                        .onChange(of: expiryDate) { _, newValue in
                            expiryDate = formatExpiryDate(newValue)
                        }
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("CVC")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField("123", text: $cvc)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .keyboardType(.numberPad)
                        .onChange(of: cvc) { _, newValue in
                            cvc = String(newValue.prefix(4))
                        }
                }
            }
            
            Button("Add Payment Method") {
                addPaymentMethod()
            }
            .buttonStyle(.borderedProminent)
            .disabled(isProcessing || !isFormValid)
            
            if isProcessing {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle())
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
    
    private var isFormValid: Bool {
        !cardholderName.isEmpty &&
        cardNumber.count >= 19 && // "1234 5678 9012 3456" format
        expiryDate.count == 5 && // "MM/YY" format
        cvc.count >= 3
    }
    
    private func addPaymentMethod() {
        isProcessing = true
        
        // Simulate payment method creation
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            isProcessing = false
            
            // Validate card number (basic Luhn algorithm check)
            let cleanCardNumber = cardNumber.replacingOccurrences(of: " ", with: "")
            if isValidCardNumber(cleanCardNumber) {
                // Generate a fake payment method ID
                let paymentMethodId = "pm_\(UUID().uuidString.prefix(24))"
                onSuccess(paymentMethodId)
            } else {
                onError("Invalid card number. Please check and try again.")
            }
        }
    }
    
    private func formatCardNumber(_ input: String) -> String {
        let cleanNumber = input.replacingOccurrences(of: " ", with: "")
        let limitedNumber = String(cleanNumber.prefix(16))
        
        var formatted = ""
        for (index, character) in limitedNumber.enumerated() {
            if index > 0 && index % 4 == 0 {
                formatted += " "
            }
            formatted += String(character)
        }
        
        return formatted
    }
    
    private func formatExpiryDate(_ input: String) -> String {
        let cleanDate = input.replacingOccurrences(of: "/", with: "")
        let limitedDate = String(cleanDate.prefix(4))
        
        if limitedDate.count >= 2 {
            let month = String(limitedDate.prefix(2))
            let year = String(limitedDate.dropFirst(2))
            return "\(month)/\(year)"
        }
        
        return limitedDate
    }
    
    private func isValidCardNumber(_ number: String) -> Bool {
        // Basic Luhn algorithm implementation
        guard number.allSatisfy(\.isNumber) else { return false }
        
        let digits = number.compactMap { Int(String($0)) }
        var sum = 0
        
        for (index, digit) in digits.reversed().enumerated() {
            var value = digit
            if index % 2 == 1 {
                value *= 2
                if value > 9 {
                    value = (value % 10) + (value / 10)
                }
            }
            sum += value
        }
        
        return sum % 10 == 0
    }
}

// MARK: - サブスクリプション選択画面
struct SubscriptionView: View {
    @StateObject private var billingService = BillingService()
    @State private var selectedPlan: SubscriptionPlan = .basic
    @State private var isProcessing = false
    @State private var errorMessage: String?
    
    enum SubscriptionPlan: String, CaseIterable {
        case basic = "basic"
        case premium = "premium"
        
        var displayName: String {
            switch self {
            case .basic:
                return "Basic Plan"
            case .premium:
                return "Premium Plan"
            }
        }
        
        var price: Double {
            switch self {
            case .basic:
                return 9.99
            case .premium:
                return 19.99
            }
        }
        
        var features: [String] {
            switch self {
            case .basic:
                return [
                    "10 GB storage",
                    "Basic file restoration",
                    "Email support"
                ]
            case .premium:
                return [
                    "100 GB storage",
                    "Priority file restoration",
                    "Advanced analytics",
                    "24/7 priority support"
                ]
            }
        }
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Choose Your Plan")
                    .font(.title)
                    .fontWeight(.bold)
                    .padding(.top)
                
                Text("Select a subscription plan that fits your needs.")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                
                LazyVStack(spacing: 16) {
                    ForEach(SubscriptionPlan.allCases, id: \.self) { plan in
                        PlanCard(
                            plan: plan,
                            isSelected: selectedPlan == plan,
                            onSelect: { selectedPlan = plan }
                        )
                    }
                }
                
                if let errorMessage = errorMessage {
                    Text(errorMessage)
                        .foregroundColor(.red)
                        .font(.caption)
                        .padding()
                        .background(Color.red.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                
                Button("Subscribe to \(selectedPlan.displayName)") {
                    subscribeToPlan()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isProcessing)
                .padding(.top)
                
                if isProcessing {
                    ProgressView("Processing subscription...")
                        .progressViewStyle(CircularProgressViewStyle())
                }
            }
            .padding()
        }
        .navigationTitle("Subscribe")
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private func subscribeToPlan() {
        // In a real implementation, this would handle the subscription flow
        // including payment method selection and Stripe subscription creation
        
        isProcessing = true
        errorMessage = nil
        
        // Simulate subscription creation
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            isProcessing = false
            
            // For demo purposes, we'll show an error asking for payment method
            if billingService.billingInfo?.paymentMethods.isEmpty != false {
                errorMessage = "Please add a payment method before subscribing."
            } else {
                // In real implementation, create subscription here
                Task {
                    do {
                        // This would use the first available payment method
                        if let paymentMethodId = billingService.billingInfo?.paymentMethods.first?.id {
                            try await billingService.createSubscription(paymentMethodId: paymentMethodId)
                        }
                    } catch {
                        await MainActor.run {
                            errorMessage = error.localizedDescription
                        }
                    }
                }
            }
        }
    }
}

struct PlanCard: View {
    let plan: SubscriptionView.SubscriptionPlan
    let isSelected: Bool
    let onSelect: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.displayName)
                        .font(.headline)
                        .fontWeight(.bold)
                    
                    Text("$\(String(format: "%.2f", plan.price))/month")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.blue)
                }
                
                Spacer()
                
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.blue)
                        .font(.title2)
                }
            }
            
            VStack(alignment: .leading, spacing: 6) {
                ForEach(plan.features, id: \.self) { feature in
                    HStack {
                        Image(systemName: "checkmark")
                            .foregroundColor(.green)
                            .font(.caption)
                        Text(feature)
                            .font(.body)
                    }
                }
            }
        }
        .padding()
        .background(Color(.systemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isSelected ? Color.blue : Color.clear, lineWidth: 2)
        )
        .onTapGesture {
            onSelect()
        }
    }
}

// MARK: - 請求書一覧画面
struct InvoicesListView: View {
    let invoices: [Invoice]
    
    var body: some View {
        List(invoices) { invoice in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Invoice #\(invoice.id.suffix(8))")
                        .fontWeight(.medium)
                    Spacer()
                    Text(invoice.amountPaidFormatted)
                        .fontWeight(.bold)
                }
                
                HStack {
                    Text(invoice.createdDate.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(invoice.status.capitalized)
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(invoice.status == "paid" ? Color.green.opacity(0.2) : Color.orange.opacity(0.2))
                        .foregroundColor(invoice.status == "paid" ? .green : .orange)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                
                Text("Period: \(invoice.periodStartDate.formatted(date: .abbreviated, time: .omitted)) - \(invoice.periodEndDate.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.vertical, 4)
        }
        .navigationTitle("Invoices")
        .navigationBarTitleDisplayMode(.inline)
    }
}

//#Preview {
//    PaymentMethodSheet(billingService: BillingService())
//}
