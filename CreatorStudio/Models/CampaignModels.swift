import Foundation
import SwiftData
import CreatorStudioCore

/// Paid promotion of a post (TikTok Promote, Meta Ads …). Entered manually – there is no
/// official API for private creator accounts. Schema V2 (0.3/0.4).
@Model
final class AdCampaign {
    var id: UUID = UUID()
    var name: String = ""
    var objective: String = ""
    var accountID: UUID?
    var postID: UUID?
    var startDate: Date = Date()
    var endDate: Date?
    var budget: Double?
    var spend: Double?
    var views: Int?
    var newFollowers: Int?
    var currencyCode: String = "EUR"
    var notes: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(name: String, accountID: UUID?, postID: UUID?) {
        self.id = UUID()
        self.name = name
        self.accountID = accountID
        self.postID = postID
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var figures: CampaignFigures {
        CampaignFigures(budget: budget, spend: spend, views: views, newFollowers: newFollowers)
    }

    var isRunning: Bool {
        let now = Date()
        return startDate <= now && (endDate.map { $0 >= now } ?? true)
    }
}
