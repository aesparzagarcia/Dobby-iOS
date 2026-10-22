//
//  OrderTrackingViewModel.swift
//  Dobby
//
//  Parity with Android `OrderTrackingViewModel` (load + poll + Google Directions route).
//

import CoreLocation
import Foundation

private let locationPollIntervalNs: UInt64 = 3_000_000_000
/// Avoid Directions API burst while courier position updates (Android: 20s).
private let routeMinIntervalNs: UInt64 = 20_000_000_000

@MainActor
@Observable
final class OrderTrackingViewModel {
    private let orderRepository: OrderRepository
    private let directionsRepository: DirectionsRepository
    private let http: DobbyHTTPClient
    let orderId: String

    var tracking: OrderTrackingDetail?
    var isLoading = true
    var errorMessage: String?
    var rateSubmitting = false
    var rateError: String?
    var draftShopStars: Int?
    var draftDeliveryStars: Int?
    var draftProductStars: [String: Int] = [:]

    /// Driving route repartidor → delivery (Google Directions), or straight segment if API fails.
    var routePoints: [CLLocationCoordinate2D] = []
    /// True when Directions did not return a street polyline.
    var usingStraightLineRoute = false

    private var pollTask: Task<Void, Never>?
    private var lastDmLat: Double?
    private var lastDmLng: Double?
    private var lastRouteFetchAt: UInt64 = 0
    private var lastRouteStatus: String?

    init(
        orderId: String,
        orderRepository: OrderRepository,
        directionsRepository: DirectionsRepository,
        http: DobbyHTTPClient
    ) {
        self.orderId = orderId
        self.orderRepository = orderRepository
        self.directionsRepository = directionsRepository
        self.http = http
    }

    func onAppear() {
        loadTracking()
        startPollingIfNeeded()
    }

    func onDisappear() {
        pollTask?.cancel()
        pollTask = nil
    }

    private func startPollingIfNeeded() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: locationPollIntervalNs)
                let status = self.tracking?.status.uppercased() ?? ""
                guard status == "ASSIGNED"
                    || status == "ON_DELIVERY"
                    || status == "OUT_FOR_PICKUP"
                    || status == "PICKED_UP" else { continue }
                switch await self.orderRepository.getOrderTracking(orderId: self.orderId) {
                case .success(let t):
                    if let t { self.onTrackingRefreshed(t) }
                case .failure:
                    break
                }
            }
        }
    }

    func loadTracking() {
        guard !orderId.isEmpty else {
            isLoading = false
            errorMessage = "Falta el identificador del pedido."
            return
        }
        Task {
            // Keep the Map mounted during refresh — toggling `isLoading` removed the Map and
            // triggered Metal "drawable destroyed while command buffer alive" crashes.
            let isInitialLoad = tracking == nil
            if isInitialLoad {
                isLoading = true
                errorMessage = nil
            }
            switch await orderRepository.getOrderTracking(orderId: orderId) {
            case .success(let t):
                isLoading = false
                if let t {
                    tracking = t
                    errorMessage = nil
                    onTrackingRefreshed(t)
                } else {
                    tracking = nil
                    errorMessage = "No encontrado: el pedido no existe o no tienes acceso."
                }
            case .failure(let e):
                isLoading = false
                tracking = nil
                if !e.shouldSuppressUserMessage {
                    errorMessage = message(for: e)
                }
            }
        }
    }

    private func onTrackingRefreshed(_ tracking: OrderTrackingDetail) {
        let dm = tracking.deliveryMan
        let lat = dm?.lat
        let lng = dm?.lng
        if lat == nil || lng == nil {
            lastDmLat = nil
            lastDmLng = nil
            self.tracking = tracking
            maybeRefreshRoute(tracking)
            return
        }
        let moved = lastDmLat == nil || lastDmLng == nil
            || abs(lat! - lastDmLat!) > 1e-5 || abs(lng! - lastDmLng!) > 1e-5
        if moved {
            lastDmLat = lat
            lastDmLng = lng
            self.tracking = tracking
            maybeRefreshRoute(tracking)
            return
        }
        self.tracking = tracking
        maybeRefreshRoute(tracking)
    }

    private func maybeRefreshRoute(_ tracking: OrderTrackingDetail) {
        // Dobby no dibuja la ruta en el mapa de seguimiento.
        if !routePoints.isEmpty || usingStraightLineRoute {
            routePoints = []
            usingStraightLineRoute = false
        }
    }

    func selectDeliveryRating(_ stars: Int) {
        guard (1 ... 5).contains(stars) else { return }
        draftDeliveryStars = stars
        rateError = nil
    }

    func selectShopRating(_ stars: Int) {
        guard (1 ... 5).contains(stars) else { return }
        draftShopStars = stars
        rateError = nil
    }

    func selectProductRating(productId: String, stars: Int) {
        guard (1 ... 5).contains(stars), !productId.isEmpty else { return }
        draftProductStars[productId] = stars
        rateError = nil
    }

    /// Guarda las estrellas elegidas y luego cierra el seguimiento.
    func finish(onDone: @escaping () -> Void) {
        guard let tracking, tracking.isDelivered, !rateSubmitting, !orderId.isEmpty else { return }
        if !tracking.hasPendingRatings {
            onDone()
            return
        }
        guard draftsComplete(tracking) else { return }
        Task {
            rateSubmitting = true
            rateError = nil
            if tracking.canRateShop {
                guard let stars = draftShopStars else {
                    failRating(nil)
                    return
                }
                switch await orderRepository.rateShop(orderId: orderId, stars: stars) {
                case .success:
                    break
                case .failure(let error):
                    if !isAlreadyRated(error) {
                        failRating(error)
                        return
                    }
                }
            }
            if tracking.canRateDelivery {
                guard let stars = draftDeliveryStars else {
                    failRating(nil)
                    return
                }
                switch await orderRepository.rateDelivery(orderId: orderId, stars: stars) {
                case .success:
                    break
                case .failure(let error):
                    if !isAlreadyRated(error) {
                        failRating(error)
                        return
                    }
                }
            }
            let products: [(productId: String, stars: Int)] = tracking.items.compactMap { item in
                guard item.canRate, let stars = draftProductStars[item.productId] else { return nil }
                return (item.productId, stars)
            }
            if products.count != tracking.items.filter(\.canRate).count {
                failRating(nil)
                return
            }
            if !products.isEmpty {
                switch await orderRepository.rateProducts(orderId: orderId, ratings: products) {
                case .success:
                    break
                case .failure(let error):
                    failRating(error)
                    return
                }
            }
            rateSubmitting = false
            onDone()
        }
    }

    private func draftsComplete(_ tracking: OrderTrackingDetail) -> Bool {
        if tracking.canRateShop, draftShopStars == nil { return false }
        if tracking.canRateDelivery, draftDeliveryStars == nil { return false }
        return !tracking.items.contains { $0.canRate && draftProductStars[$0.productId] == nil }
    }

    private func failRating(_ error: OrderRepositoryError?) {
        rateSubmitting = false
        if let error, !error.shouldSuppressUserMessage {
            rateError = message(for: error)
        } else if error == nil {
            rateError = "No se pudo guardar la valoración"
        }
    }

    private func isAlreadyRated(_ error: OrderRepositoryError) -> Bool {
        message(for: error).localizedCaseInsensitiveContains("ya valoraste")
    }

    func clearRateError() {
        rateError = nil
    }

    private func message(for error: OrderRepositoryError) -> String {
        switch error {
        case .notAuthenticated:
            return "Sesión no válida. Vuelve a iniciar sesión."
        case .invalidRequest(let msg):
            return msg
        case .http(let he):
            return http.userFacingMessage(from: he)
        }
    }
}
