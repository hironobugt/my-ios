import SwiftUI

struct BillingView: View {
    @StateObject private var billingService = BillingService()
    @EnvironmentObject private var authService: AuthService
    @State private var showingPaymentMethodSheet = false
    @State private var showingCancelAlert = false
    @State private var showingDeleteAlert = false
    
    var body: some View {
        NavigationView {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if billingService.isLoading {
                        ProgressView("Loading billing information...")
                            .frame(maxWidth: .infinity, minHeight: 100)
                    } else {
                        // エラー表示
                        if let error = billingService.error {
                            ErrorCard(message: error) {
                                billingService.clearError()
                            }
                        }
                        
                        // サブスクリプション情報
                        SubscriptionCard(
                            subscription: billingService.billingInfo?.subscription,
                            onCancelSubscription: {
                                showingCancelAlert = true
                            }
                        )
                        
                        // 利用状況
                        if let usage = billingService.usage {
                            UsageCard(usage: usage)
                        }
                        
                        // 決済方法
                        PaymentMethodsCard(
                            paymentMethods: billingService.billingInfo?.paymentMethods ?? [],
                            onAddPaymentMethod: {
                                showingPaymentMethodSheet = true
                            },
                            onRemovePaymentMethod: { paymentMethodId in
                                Task {
                                    try await billingService.removePaymentMethod(paymentMethodId: paymentMethodId)
                                }
                            }
                        )
                        
                        // 請求書
                        if !billingService.invoices.isEmpty {
                            InvoicesCard(invoices: billingService.invoices)
                        }
                        
                        // アカウント削除
                        DangerZoneCard {
                            showingDeleteAlert = true
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Billing & Payments")
            .refreshable {
                await loadBillingData()
            }
        }
        .onAppear {
            Task {
                await loadBillingData()
            }
        }
        .sheet(isPresented: $showingPaymentMethodSheet) {
            PaymentMethodSheet(billingService: billingService)
        }
        .alert("Cancel Subscription", isPresented: $showingCancelAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Confirm", role: .destructive) {
                Task {
                    try await billingService.cancelSubscription()
                }
            }
        } message: {
            Text("Are you sure you want to cancel your subscription? You will lose access to premium features at the end of your current billing period.")
        }
        .alert("Delete Account", isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                Task {
                    try await billingService.deleteAccount()
                    authService.signOut()
                }
            }
        } message: {
            Text("This action cannot be undone. All your data will be permanently deleted.")
        }
    }
    
    private func loadBillingData() async {
        await billingService.loadBillingInfo()
        await billingService.loadUsage()
        await billingService.loadInvoices()
    }
}

// MARK: - サブスクリプションカード
struct SubscriptionCard: View {
    let subscription: Subscription?
    let onCancelSubscription: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "creditcard.fill")
                    .foregroundColor(.blue)
                Text("Subscription")
                    .font(.headline)
                Spacer()
            }
            
            if let subscription = subscription {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Status:")
                            .foregroundColor(.secondary)
                        Text(SubscriptionStatus(rawValue: subscription.status)?.displayName ?? subscription.status)
                            .foregroundColor(SubscriptionStatus(rawValue: subscription.status)?.isActive == true ? .green : .red)
                            .fontWeight(.medium)
                    }
                    
                    HStack {
                        Text("Current Period:")
                            .foregroundColor(.secondary)
                        Text("\(subscription.currentPeriodStartDate.formatted(date: .abbreviated, time: .omitted)) - \(subscription.currentPeriodEndDate.formatted(date: .abbreviated, time: .omitted))")
                    }
                    
                    if subscription.cancelAtPeriodEnd {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text("Subscription will end on \(subscription.currentPeriodEndDate.formatted(date: .abbreviated, time: .omitted))")
                                .foregroundColor(.orange)
                        }
                    }
                }
                
                if SubscriptionStatus(rawValue: subscription.status)?.isActive == true && !subscription.cancelAtPeriodEnd {
                    Button("Cancel Subscription", action: onCancelSubscription)
                        .foregroundColor(.red)
                }
            } else {
                Text("No active subscription")
                    .foregroundColor(.secondary)
                
                NavigationLink("Subscribe", destination: SubscriptionView())
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .background(Color(.systemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - 利用状況カード
struct UsageCard: View {
    let usage: Usage
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // ヘッダー
            HStack {
                Image(systemName: "chart.bar.fill")
                    .foregroundColor(.green)
                VStack(alignment: .leading) {
                    Text("Usage This Month")
                        .font(.headline)
                    Text(usage.periodMonth)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
            
            // 使用量グリッド
            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 12) {
                // ストレージ使用量
                UsageItem(
                    title: "Storage Used",
                    value: usage.formattedStorageGB,
                    cost: usage.storageCost,
                    icon: "externaldrive.fill",
                    color: .blue
                )
                
                // アップロード
                UsageItem(
                    title: "Uploads",
                    value: "\(usage.uploadCount) files (\(usage.formattedUploadGB))",
                    cost: usage.uploadCost,
                    icon: "arrow.up.circle.fill",
                    color: .green
                )
                
                // 復元
                UsageItem(
                    title: "Restores",
                    value: "\(usage.restoreCount) files (\(usage.formattedRestoreGB))",
                    cost: usage.restoreCost,
                    icon: "arrow.down.circle.fill",
                    color: .orange
                )
                
                // 基本料金
                UsageItem(
                    title: "Base Fee",
                    value: "Monthly",
                    cost: usage.baseFee,
                    icon: "creditcard.fill",
                    color: .purple
                )
                
                // API リクエスト
                UsageItem(
                    title: "API Requests",
                    value: "\(usage.apiRequestCount) requests",
                    cost: usage.apiRequestCost,
                    icon: "network",
                    color: .cyan
                )
                
                // サムネイル表示
                UsageItem(
                    title: "Thumbnail Views",
                    value: "\(usage.thumbnailViews) views",
                    cost: usage.thumbnailCost,
                    icon: "photo.fill",
                    color: .pink
                )
            }
            
            Divider()
            
            // 料金詳細
            VStack(spacing: 8) {
                HStack {
                    Text("Pricing Details")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    Spacer()
                }
                
                VStack(spacing: 4) {
                    PricingDetailRow(label: "Storage", rate: "$\(String(format: "%.3f", usage.pricing.storage))/GB/month")
                    PricingDetailRow(label: "Upload", rate: "$\(String(format: "%.2f", usage.pricing.upload))/GB")
                    PricingDetailRow(label: "Restore", rate: "$\(String(format: "%.2f", usage.pricing.restore))/GB")
                    PricingDetailRow(label: "Base Fee", rate: "$\(String(format: "%.2f", usage.pricing.baseFee))/month")
                    PricingDetailRow(label: "API Requests", rate: "$\(String(format: "%.6f", usage.pricing.apiRequests))/request")
                    PricingDetailRow(label: "Thumbnail Views", rate: "$\(String(format: "%.4f", usage.pricing.thumbnailDelivery))/view")
                }
            }
            
            Divider()
            
            // 合計コスト
            HStack {
                Text("Total Cost:")
                    .font(.headline)
                Spacer()
                Text(usage.formattedTotalCost)
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(.primary)
            }
        }
        .padding()
        .background(Color(.systemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
    

}

struct UsageItem: View {
    let title: String
    let value: String
    let cost: Double
    let icon: String?
    let color: Color?
    
    init(title: String, value: String, cost: Double, icon: String? = nil, color: Color? = nil) {
        self.title = title
        self.value = value
        self.cost = cost
        self.icon = icon
        self.color = color
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if let icon = icon {
                    Image(systemName: icon)
                        .foregroundColor(color ?? .blue)
                        .font(.caption)
                }
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
            }
            
            Text(value)
                .font(.body)
                .fontWeight(.medium)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            
            Text(formatCurrency(cost))
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundColor(color ?? .blue)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
    
    private func formatCurrency(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        return formatter.string(from: NSNumber(value: amount)) ?? "$0.00"
    }
}

struct PricingDetailRow: View {
    let label: String
    let rate: String
    
    var body: some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Text(rate)
                .font(.caption)
                .fontWeight(.medium)
        }
    }
}

// MARK: - 決済方法カード
struct PaymentMethodsCard: View {
    let paymentMethods: [PaymentMethod]
    let onAddPaymentMethod: () -> Void
    let onRemovePaymentMethod: (String) -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "creditcard")
                    .foregroundColor(.purple)
                Text("Payment Methods")
                    .font(.headline)
                Spacer()
                Button("Add", action: onAddPaymentMethod)
                    .font(.caption)
                    .buttonStyle(.borderedProminent)
            }
            
            if paymentMethods.isEmpty {
                Text("No payment methods added")
                    .foregroundColor(.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(paymentMethods) { paymentMethod in
                    PaymentMethodRow(
                        paymentMethod: paymentMethod,
                        onRemove: { onRemovePaymentMethod(paymentMethod.id) }
                    )
                }
            }
        }
        .padding()
        .background(Color(.systemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct PaymentMethodRow: View {
    let paymentMethod: PaymentMethod
    let onRemove: () -> Void
    
    var body: some View {
        HStack {
            Image(systemName: paymentMethod.type == "card" ? "creditcard.fill" : "doc.fill")
                .foregroundColor(.blue)
            
            VStack(alignment: .leading, spacing: 2) {
                if let card = paymentMethod.card {
                    Text(card.displayText)
                        .fontWeight(.medium)
                    Text("Expires \(card.expirationText)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    Text(paymentMethod.type.capitalized)
                        .fontWeight(.medium)
                }
            }
            
            Spacer()
            
            Button("Remove", action: onRemove)
                .font(.caption)
                .foregroundColor(.red)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - エラーカード
struct ErrorCard: View {
    let message: String
    let onDismiss: () -> Void
    
    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.red)
            Text(message)
                .foregroundColor(.red)
            Spacer()
            Button("Dismiss", action: onDismiss)
                .font(.caption)
        }
        .padding()
        .background(Color.red.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - 請求書カード
struct InvoicesCard: View {
    let invoices: [Invoice]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "doc.text.fill")
                    .foregroundColor(.orange)
                Text("Recent Invoices")
                    .font(.headline)
                Spacer()
            }
            
            ForEach(invoices.prefix(5)) { invoice in
                InvoiceRow(invoice: invoice)
            }
            
            if invoices.count > 5 {
                NavigationLink("View All Invoices") {
                    InvoicesListView(invoices: invoices)
                }
                .font(.caption)
            }
        }
        .padding()
        .background(Color(.systemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct InvoiceRow: View {
    let invoice: Invoice
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(invoice.createdDate.formatted(date: .abbreviated, time: .omitted))
                    .fontWeight(.medium)
                Text("\(invoice.periodStartDate.formatted(date: .abbreviated, time: .omitted)) - \(invoice.periodEndDate.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            VStack(alignment: .trailing, spacing: 2) {
                Text(invoice.amountPaidFormatted)
                    .fontWeight(.medium)
                Text(invoice.status.capitalized)
                    .font(.caption)
                    .foregroundColor(invoice.status == "paid" ? .green : .orange)
            }
            
            if let url = invoice.hostedInvoiceUrl {
                Link("View", destination: URL(string: url)!)
                    .font(.caption)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - 危険ゾーンカード
struct DangerZoneCard: View {
    let onDeleteAccount: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.red)
                Text("Danger Zone")
                    .font(.headline)
                    .foregroundColor(.red)
                Spacer()
            }
            
            Text("Once you delete your account, there is no going back. All your data will be permanently deleted.")
                .font(.caption)
                .foregroundColor(.secondary)
            
            Button("Delete Account", action: onDeleteAccount)
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.red)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .padding()
        .background(Color(.systemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.red.opacity(0.3), lineWidth: 1)
        )
    }
}

//#Preview {
//    BillingView()
//        .environmentObject(AuthService.shared)
//}
