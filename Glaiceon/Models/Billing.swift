import Foundation

// MARK: - 料金プラン設定
struct PricingConfig {
    static let storage: Double = 0.012        // $0.012 per GB per month
    static let upload: Double = 0.09          // $0.09 per GB uploaded  
    static let restore: Double = 0.40         // $0.40 per GB restored
    static let baseFee: Double = 3.00         // $3.00 monthly base fee
    static let thumbnailDelivery: Double = 0.0005  // $0.0005 per thumbnail view
    static let apiRequests: Double = 0.000008 // $0.000008 per API request
}

// MARK: - 請求情報
struct BillingInfo: Codable {
    let customer: Customer?
    let subscription: Subscription?
    let paymentMethods: [PaymentMethod]
}

struct Customer: Codable {
    let userId: String
    let stripeCustomerId: String?
    let email: String
    let name: String
    let subscriptionStatus: String
}

struct Subscription: Codable {
    let id: String
    let status: String
    let currentPeriodStart: Int64
    let currentPeriodEnd: Int64
    let cancelAtPeriodEnd: Bool
    
    var currentPeriodStartDate: Date {
        Date(timeIntervalSince1970: TimeInterval(currentPeriodStart))
    }
    
    var currentPeriodEndDate: Date {
        Date(timeIntervalSince1970: TimeInterval(currentPeriodEnd))
    }
}

struct PaymentMethod: Codable, Identifiable {
    let id: String
    let type: String
    let card: Card?
}

struct Card: Codable {
    let brand: String
    let last4: String
    let expMonth: Int
    let expYear: Int
    
    var displayText: String {
        "\(brand.capitalized) •••• \(last4)"
    }
    
    var expirationText: String {
        String(format: "%02d/%02d", expMonth, expYear % 100)
    }
}

// MARK: - 利用状況
struct Usage: Codable {
    let userId: String
    let periodMonth: String
    let storageGB: Double
    let uploadCount: Int
    let restoreCount: Int
    let uploadGB: Double
    let restoreGB: Double
    let apiRequestCount: Int
    let thumbnailViews: Int
    let lastUpdated: String?
    let totalCost: Double
    let costs: [String: Double]
    let pricing: PricingInfo
    
    var storageCost: Double {
        costs["storage"] ?? 0.0
    }
    
    var uploadCost: Double {
        costs["upload"] ?? 0.0
    }
    
    var restoreCost: Double {
        costs["restore"] ?? 0.0
    }
    
    var baseFee: Double {
        costs["baseFee"] ?? 0.0
    }
    
    var apiRequestCost: Double {
        costs["apiRequests"] ?? 0.0
    }
    
    var thumbnailCost: Double {
        costs["thumbnailDelivery"] ?? 0.0
    }
    
    // フォーマット済みの値
    var formattedStorageGB: String {
        String(format: "%.2f GB", storageGB)
    }
    
    var formattedUploadGB: String {
        String(format: "%.2f GB", uploadGB)
    }
    
    var formattedRestoreGB: String {
        String(format: "%.2f GB", restoreGB)
    }
    
    var formattedTotalCost: String {
        formatCurrency(totalCost)
    }
    
    var formattedStorageCost: String {
        formatCurrency(storageCost)
    }
    
    var formattedUploadCost: String {
        formatCurrency(uploadCost)
    }
    
    var formattedRestoreCost: String {
        formatCurrency(restoreCost)
    }
    
    var formattedBaseFee: String {
        formatCurrency(baseFee)
    }
    
    var formattedApiRequestCost: String {
        formatCurrency(apiRequestCost)
    }
    
    var formattedThumbnailCost: String {
        formatCurrency(thumbnailCost)
    }
    
    private func formatCurrency(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        return formatter.string(from: NSNumber(value: amount)) ?? "$0.00"
    }
}

struct PricingInfo: Codable {
    let storage: Double      // per GB per month
    let upload: Double       // per GB uploaded
    let restore: Double      // per GB restored
    let baseFee: Double      // monthly base fee
    let apiRequests: Double  // per API request
    let thumbnailDelivery: Double // per thumbnail view
}

// MARK: - 請求書
struct Invoice: Codable, Identifiable {
    let id: String
    let amountPaid: Int
    let amountDue: Int
    let currency: String
    let status: String
    let created: Int64
    let periodStart: Int64
    let periodEnd: Int64
    let hostedInvoiceUrl: String?
    let invoicePdf: String?
    
    var createdDate: Date {
        Date(timeIntervalSince1970: TimeInterval(created))
    }
    
    var periodStartDate: Date {
        Date(timeIntervalSince1970: TimeInterval(periodStart))
    }
    
    var periodEndDate: Date {
        Date(timeIntervalSince1970: TimeInterval(periodEnd))
    }
    
    var amountPaidFormatted: String {
        formatCurrency(amountPaid)
    }
    
    var amountDueFormatted: String {
        formatCurrency(amountDue)
    }
    
    private func formatCurrency(_ amount: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency.uppercased()
        return formatter.string(from: NSNumber(value: Double(amount) / 100.0)) ?? "$0.00"
    }
}

// MARK: - API リクエスト・レスポンス
struct BillingRequest: Codable {
    let action: String
    let customerId: String?
    let paymentMethodId: String?
    let subscriptionId: String?
    let limit: Int?
}

struct UsageRequest: Codable {
    let action: String
    let month: String?
}

struct BillingResponse: Codable {
    let success: Bool
    let message: String?
    let data: BillingData?
}

struct BillingData: Codable {
    let customer: Customer?
    let subscription: Subscription?
    let paymentMethods: [PaymentMethod]?
    let clientSecret: String?
    let setupIntentId: String?
    let invoices: [Invoice]?
}

struct UsageResponse: Codable {
    let success: Bool?
    let data: UsageData?
    let message: String?
    let error: String?
    
    // レスポンスが直接UsageDataの場合もサポート
    let usage: UsageInfo?
    let costs: [String: Double?]?
    let totalCost: Double?
    let pricing: PricingInfo?
    
    // 成功判定のヘルパー
    var isSuccess: Bool {
        return success ?? (error == nil)
    }
    
    // データ取得のヘルパー
    var usageData: UsageData? {
        if let data = data {
            return data
        } else if let usage = usage, let costs = costs, let pricing = pricing {
            // 直接レスポンスからUsageDataを構築
            return UsageData(
                usage: usage,
                costs: costs,
                totalCost: totalCost,
                pricing: pricing
            )
        }
        return nil
    }
}

struct UsageData: Codable {
    let usage: UsageInfo
    let costs: [String: Double?]  // null値を許可
    let totalCost: Double?        // null値を許可
    let pricing: PricingInfo
}

struct UsageInfo: Codable {
    let userId: String
    let periodMonth: String
    let storageGB: Double?
    let uploadCount: Int?
    let restoreCount: Int?
    let uploadGB: Double?
    let restoreGB: Double?
    let apiRequestCount: Int?
    let thumbnailViews: Int?
    let lastUpdated: String?
    let totalCost: Double?
}

struct InvoicesResponse: Codable {
    let success: Bool
    let data: [Invoice]?
    let message: String?
}

// MARK: - エラー
enum BillingError: LocalizedError {
    case invalidResponse
    case networkError(String)
    case paymentFailed(String)
    case subscriptionError(String)
    case customerNotFound
    case paymentMethodRequired
    
    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Invalid response from server"
        case .networkError(let message):
            return "Network error: \(message)"
        case .paymentFailed(let message):
            return "Payment failed: \(message)"
        case .subscriptionError(let message):
            return "Subscription error: \(message)"
        case .customerNotFound:
            return "Customer not found"
        case .paymentMethodRequired:
            return "Payment method is required"
        }
    }
}

// MARK: - サブスクリプション状態
enum SubscriptionStatus: String, CaseIterable {
    case active = "active"
    case canceled = "canceled"
    case incomplete = "incomplete"
    case incompleteExpired = "incomplete_expired"
    case pastDue = "past_due"
    case trialing = "trialing"
    case unpaid = "unpaid"
    
    var displayName: String {
        switch self {
        case .active:
            return "Active"
        case .canceled:
            return "Canceled"
        case .incomplete:
            return "Incomplete"
        case .incompleteExpired:
            return "Expired"
        case .pastDue:
            return "Past Due"
        case .trialing:
            return "Trial"
        case .unpaid:
            return "Unpaid"
        }
    }
    
    var isActive: Bool {
        self == .active || self == .trialing
    }
}
