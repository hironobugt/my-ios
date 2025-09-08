import Foundation
import Combine

@MainActor
class BillingService: ObservableObject {
    @Published var billingInfo: BillingInfo?
    @Published var usage: Usage?
    @Published var invoices: [Invoice] = []
    @Published var isLoading = false
    @Published var error: String?
    
    private let apiService: APIService
    private var cancellables = Set<AnyCancellable>()
    
    init(apiService: APIService = APIService.shared) {
        self.apiService = apiService
    }
    
    // MARK: - 請求情報取得
    func loadBillingInfo() async {
        isLoading = true
        error = nil
        
        do {
            let request = BillingRequest(
                action: "get_customer_info",
                customerId: nil,
                paymentMethodId: nil,
                subscriptionId: nil
            )
            
            let response: BillingResponse = try await apiService.request(
                endpoint: "/billing",
                method: .POST,
                body: request
            )
            
            if response.success, let data = response.data {
                billingInfo = BillingInfo(
                    customer: data.customer,
                    subscription: data.subscription,
                    paymentMethods: data.paymentMethods ?? []
                )
            } else {
                error = response.message ?? "Failed to load billing information"
            }
        } catch {
            self.error = error.localizedDescription
        }
        
        isLoading = false
    }
    
    // MARK: - 利用状況取得
    func loadUsage() async {
        do {
            let response: UsageResponse = try await apiService.request(
                endpoint: "/usage",
                method: .GET
            )
            
            if response.success {
                usage = response.data
            } else {
                error = response.message ?? "Failed to load usage information"
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
    
    // MARK: - 請求書取得
    func loadInvoices() async {
        do {
            let response: InvoicesResponse = try await apiService.request(
                endpoint: "/billing/invoices",
                method: .GET
            )
            
            if response.success {
                invoices = response.data ?? []
            } else {
                error = response.message ?? "Failed to load invoices"
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
    
    // MARK: - Stripeカスタマー作成
    func createCustomer(email: String, name: String) async throws -> String {
        let request = BillingRequest(
            action: "create_customer",
            customerId: nil,
            paymentMethodId: nil,
            subscriptionId: nil
        )
        
        let response: BillingResponse = try await apiService.request(
            endpoint: "/billing",
            method: .POST,
            body: request
        )
        
        guard response.success,
              let customer = response.data?.customer,
              let customerId = customer.stripeCustomerId else {
            throw BillingError.customerNotFound
        }
        
        return customerId
    }
    
    // MARK: - 決済方法追加のセットアップ
    func setupPaymentMethod() async throws -> String {
        let request = BillingRequest(
            action: "create_setup_intent",
            customerId: nil,
            paymentMethodId: nil,
            subscriptionId: nil
        )
        
        let response: BillingResponse = try await apiService.request(
            endpoint: "/billing",
            method: .POST,
            body: request
        )
        
        guard response.success,
              let clientSecret = response.data?.clientSecret else {
            throw BillingError.paymentMethodRequired
        }
        
        return clientSecret
    }
    
    // MARK: - 決済方法確認
    func confirmPaymentMethod(paymentMethodId: String) async throws {
        let request = BillingRequest(
            action: "attach_payment_method",
            customerId: nil,
            paymentMethodId: paymentMethodId,
            subscriptionId: nil
        )
        
        let response: BillingResponse = try await apiService.request(
            endpoint: "/billing",
            method: .POST,
            body: request
        )
        
        guard response.success else {
            throw BillingError.paymentFailed(response.message ?? "Payment method attachment failed")
        }
        
        // 請求情報を再読み込み
        await loadBillingInfo()
    }
    
    // MARK: - サブスクリプション開始
    func createSubscription(paymentMethodId: String) async throws {
        let request = BillingRequest(
            action: "create_subscription",
            customerId: nil,
            paymentMethodId: paymentMethodId,
            subscriptionId: nil
        )
        
        let response: BillingResponse = try await apiService.request(
            endpoint: "/billing",
            method: .POST,
            body: request
        )
        
        guard response.success else {
            throw BillingError.subscriptionError(response.message ?? "Subscription creation failed")
        }
        
        // 請求情報を再読み込み
        await loadBillingInfo()
    }
    
    // MARK: - サブスクリプションキャンセル
    func cancelSubscription() async throws {
        guard let subscription = billingInfo?.subscription else {
            throw BillingError.subscriptionError("No active subscription found")
        }
        
        let request = BillingRequest(
            action: "cancel_subscription",
            customerId: nil,
            paymentMethodId: nil,
            subscriptionId: subscription.id
        )
        
        let response: BillingResponse = try await apiService.request(
            endpoint: "/billing",
            method: .POST,
            body: request
        )
        
        guard response.success else {
            throw BillingError.subscriptionError(response.message ?? "Subscription cancellation failed")
        }
        
        // 請求情報を再読み込み
        await loadBillingInfo()
    }
    
    // MARK: - 決済方法削除
    func removePaymentMethod(paymentMethodId: String) async throws {
        let request = BillingRequest(
            action: "detach_payment_method",
            customerId: nil,
            paymentMethodId: paymentMethodId,
            subscriptionId: nil
        )
        
        let response: BillingResponse = try await apiService.request(
            endpoint: "/billing",
            method: .POST,
            body: request
        )
        
        guard response.success else {
            throw BillingError.paymentFailed(response.message ?? "Payment method removal failed")
        }
        
        // 請求情報を再読み込み
        await loadBillingInfo()
    }
    
    // MARK: - アカウント削除
    func deleteAccount() async throws {
        let request = BillingRequest(
            action: "delete_account",
            customerId: nil,
            paymentMethodId: nil,
            subscriptionId: nil
        )
        
        let response: BillingResponse = try await apiService.request(
            endpoint: "/billing",
            method: .POST,
            body: request
        )
        
        guard response.success else {
            throw BillingError.subscriptionError(response.message ?? "Account deletion failed")
        }
    }
    
    // MARK: - 計算ヘルパー
    func calculateMonthlyCost(usage: Usage) -> Double {
        let storageCost = usage.storageGB * PricingConfig.storage
        let uploadCost = usage.uploadGB * PricingConfig.upload
        let restoreCost = usage.restoreGB * PricingConfig.restore
        
        return PricingConfig.baseFee + storageCost + uploadCost + restoreCost
    }
    
    func formatCurrency(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        return formatter.string(from: NSNumber(value: amount)) ?? "$0.00"
    }
    
    // MARK: - エラークリア
    func clearError() {
        error = nil
    }
}
