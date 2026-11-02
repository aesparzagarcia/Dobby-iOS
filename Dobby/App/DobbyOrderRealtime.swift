//
//  DobbyOrderRealtime.swift
//  Dobby
//

import FirebaseAuth
import FirebaseFirestore
import Foundation

enum DobbyOrderRealtime {
    static let orderChangedNotification = Notification.Name("com.ares.Dobby.orderChanged")
    /// User tapped a push — open `OrderTrackingScreen` for `order_id` in userInfo.
    static let openOrderTrackingNotification = Notification.Name("com.ares.Dobby.openOrderTracking")
    /// User tapped a promotion push — open product detail for `product_id` / `shop_id` in userInfo.
    static let openProductPromotionNotification = Notification.Name("com.ares.Dobby.openProductPromotion")
    /// User tapped a new-restaurant push — open the shop screen for `shop_id` in userInfo.
    static let openShopNotification = Notification.Name("com.ares.Dobby.openShop")

    /// Holds product deep link until `MainTabView` is ready (cold start from push).
    enum PendingProductPromotion {
        private(set) static var productId: String?
        private(set) static var shopId: String?
        private(set) static var productName: String?
        private(set) static var discountPercent: Int?

        static func store(
            productId: String,
            shopId: String?,
            productName: String? = nil,
            discountPercent: Int? = nil
        ) {
            let id = productId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty else { return }
            self.productId = id
            let trimmedShop = shopId?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            self.shopId = (trimmedShop?.isEmpty == false) ? trimmedShop : nil
            let trimmedName = productName?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            self.productName = (trimmedName?.isEmpty == false) ? trimmedName : nil
            if let discountPercent {
                self.discountPercent = max(1, min(100, discountPercent))
            } else {
                self.discountPercent = nil
            }
        }

        static func consume() -> (productId: String, shopId: String?, productName: String?, discountPercent: Int?)? {
            guard let id = productId, !id.isEmpty else { return nil }
            let result = (id, shopId, productName, discountPercent)
            productId = nil
            shopId = nil
            productName = nil
            discountPercent = nil
            return result
        }
    }

    /// Holds a restaurant deep link until `MainTabView` is ready (cold start from push).
    enum PendingShop {
        private(set) static var shopId: String?
        private(set) static var shopName: String?

        static func store(shopId: String, shopName: String?) {
            let id = shopId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty else { return }
            self.shopId = id
            let trimmed = shopName?.trimmingCharacters(in: .whitespacesAndNewlines)
            self.shopName = (trimmed?.isEmpty == false) ? trimmed : nil
        }

        static func consume() -> (shopId: String, shopName: String?)? {
            guard let id = shopId, !id.isEmpty else { return nil }
            let result = (id, shopName)
            shopId = nil
            shopName = nil
            return result
        }
    }

    private static var listener: ListenerRegistration?
    private static var listeningUserId: String?

    static func start(sessionStore: SessionStore, api: DobbyHTTPClient) async {
        guard sessionStore.isLoggedIn else {
            stop()
            return
        }
        await signIn(api: api, sessionStore: sessionStore)
        guard let userId = sessionStore.userId()?.trimmingCharacters(in: .whitespacesAndNewlines),
              !userId.isEmpty else { return }
        if userId == listeningUserId, listener != nil { return }

        stop()
        listeningUserId = userId
        listener = Firestore.firestore()
            .collection("users")
            .document(userId)
            .collection("order_signals")
            .addSnapshotListener { snapshot, _ in
                let orderId = snapshot?.documentChanges.last?.document.documentID
                DispatchQueue.main.async {
                    NotificationCenter.default.post(
                        name: orderChangedNotification,
                        object: nil,
                        userInfo: orderId.map { ["order_id": $0] }
                    )
                }
            }
    }

    static func stop() {
        listener?.remove()
        listener = nil
        listeningUserId = nil
    }

    static func signOut() {
        stop()
        try? Auth.auth().signOut()
    }

    private static func signIn(api: DobbyHTTPClient, sessionStore: SessionStore) async {
        guard let bearer = sessionStore.accessToken() else { return }
        let result = await api.fetchFirebaseCustomToken(bearerToken: bearer)
        guard case .success(let token) = result, !token.isEmpty else { return }
        do {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask {
                    _ = try await Auth.auth().signIn(withCustomToken: token)
                }
                group.addTask {
                    try await Task.sleep(nanoseconds: 8_000_000_000)
                    throw CancellationError()
                }
                try await group.next()
                group.cancelAll()
            }
        } catch {
            // Firebase not configured, token invalid, or sign-in exceeded budget.
        }
    }
}
