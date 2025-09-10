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
                action: "get-billing-info",
                customerId: nil,
                paymentMethodId: nil,
                subscriptionId: nil,
                limit: nil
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
            let request = UsageRequest(
                action: "get-current-usage",
                month: nil
            )
            
            let response: UsageResponse = try await apiService.request(
                endpoint: "/usage",
                method: .POST,
                body: request
            )
            
            if response.isSuccess, let data = response.usageData {
                // UsageDataからUsageオブジェクトを作成
                // null値を0.0に変換してcostsマップを作成
                let rawCosts = data.costs
                
                // 二重オプショナルを適切に処理
                func safeGetCost(_ key: String) -> Double {
                    guard let optionalValue = rawCosts[key] else { return 0.0 }
                    return optionalValue ?? 0.0
                }
                
                let storageCost = safeGetCost("storage")
                let uploadCost = safeGetCost("uploads")
                let restoreCost = safeGetCost("restores")
                let baseFee = safeGetCost("baseFee")
                let apiRequestsCost = safeGetCost("apiRequests")
                let thumbnailCost = safeGetCost("thumbnails")
                
                let safeCosts: [String: Double] = [
                    "storage": storageCost,
                    "upload": uploadCost,  // "uploads" -> "upload"
                    "restore": restoreCost, // "restores" -> "restore"
                    "baseFee": baseFee,
                    "apiRequests": apiRequestsCost,
                    "thumbnailDelivery": thumbnailCost // "thumbnails" -> "thumbnailDelivery"
                ]
                
                // totalCostを計算（null値の場合は各コストの合計を使用）
                let calculatedTotalCost = data.totalCost ?? safeCosts.values.reduce(0.0, +)
                
                print("📊 Usage data received:")
                print("  - Storage GB: \(data.usage.storageGB ?? 0.0)")
                print("  - Upload Count: \(data.usage.uploadCount ?? 0)")
                print("  - Restore Count: \(data.usage.restoreCount ?? 0)")
                print("  - Thumbnail Views: \(data.usage.thumbnailViews ?? 0)")
                print("  - Total Cost: \(calculatedTotalCost)")
                print("  - Raw Costs: \(rawCosts)")
                print("  - Mapped Costs: \(safeCosts)")
                
                usage = Usage(
                    userId: data.usage.userId,
                    periodMonth: data.usage.periodMonth,
                    storageGB: data.usage.storageGB ?? 0.0,
                    uploadCount: data.usage.uploadCount ?? 0,
                    restoreCount: data.usage.restoreCount ?? 0,
                    uploadGB: data.usage.uploadGB ?? 0.0,
                    restoreGB: data.usage.restoreGB ?? 0.0,
                    apiRequestCount: data.usage.apiRequestCount ?? 0,
                    thumbnailViews: data.usage.thumbnailViews ?? 0,
                    lastUpdated: data.usage.lastUpdated,
                    totalCost: calculatedTotalCost,
                    costs: safeCosts,
                    pricing: data.pricing
                )
                
                // Usage読み込み成功時はエラーをクリア（他の処理が成功している場合）
                if billingInfo != nil {
                    error = nil
                }
            } else {
                // Usage読み込み失敗時は、他の情報が正常に読み込まれていればエラーを表示しない
                if billingInfo == nil {
                    error = response.message ?? "Failed to load usage information"
                }
                print("⚠️ Usage loading failed: \(response.message ?? "Unknown error")")
            }
        } catch {
            // Usage読み込み失敗時は、他の情報が正常に読み込まれていればエラーを表示しない
            if billingInfo == nil {
                self.error = error.localizedDescription
            }
            print("❌ Usage loading error: \(error.localizedDescription)")
        }
    }
    
    // MARK: - 請求書取得
    func loadInvoices() async {
        do {
            let request = BillingRequest(
                action: "get-invoices",
                customerId: nil,
                paymentMethodId: nil,
                subscriptionId: nil,
                limit: 10
            )
            
            let response: BillingResponse = try await apiService.request(
                endpoint: "/billing",
                method: .POST,
                body: request
            )
            
            if response.success, let data = response.data {
                invoices = data.invoices ?? []
                // Invoices読み込み成功時はエラーをクリア（他の処理が成功している場合）
                if billingInfo != nil {
                    error = nil
                }
            } else {
                // Invoices読み込み失敗時は、他の情報が正常に読み込まれていればエラーを表示しない
                if billingInfo == nil {
                    error = response.message ?? "Failed to load invoices"
                }
                print("⚠️ Invoices loading failed: \(response.message ?? "Unknown error")")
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
            subscriptionId: nil,
            limit: nil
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
            subscriptionId: nil,
            limit: nil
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
            subscriptionId: nil,
            limit: nil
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
            subscriptionId: nil,
            limit: nil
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
            subscriptionId: subscription.id,
            limit: nil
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
            subscriptionId: nil,
            limit: nil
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
            subscriptionId: nil,
            limit: nil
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
