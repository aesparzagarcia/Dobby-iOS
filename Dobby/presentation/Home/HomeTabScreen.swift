//
//  HomeTabScreen.swift
//  Dobby
//

import SwiftUI
import UIKit

private enum HomePalette {
    static let primary = HomeScreenPalette.primary
}

/// Single navigation stack so Back always pops one level (shop → product → cart), never jumps to home.
private enum HomeStackRoute: Hashable {
    case shop(ShopDetailRoute)
    case featuredPlaces
    case bestSellers
    case product(ProductDetailRoute)
    case service(serviceId: String)
    case ad(adId: String)
    case cart
    case activeOrders
    case orderTracking(orderId: String)

    var crashlyticsScreen: String {
        switch self {
        case .shop: return "shop"
        case .featuredPlaces: return "featured_places"
        case .bestSellers: return "best_sellers"
        case .product: return "product"
        case .service: return "service"
        case .ad: return "ad"
        case .cart: return "cart"
        case .activeOrders: return "active_orders"
        case .orderTracking: return "order_tracking"
        }
    }
}

struct HomeTabScreen: View {
    @Bindable var viewModel: HomeTabViewModel
    let placesRepository: PlacesRepository
    let adsRepository: AdsRepository
    let favoritesStore: FavoritesStore
    let userAddressRepository: UserAddressRepository
    let placesAutocompleteRepository: PlacesAutocompleteRepository
    let orderRepository: OrderRepository
    let directionsRepository: DirectionsRepository
    let httpClient: DobbyHTTPClient
    /// When `true`, `MainTabView` hides the bottom floating tab bar (e.g. shop detail is visible).
    @Binding var mainTabBarHidden: Bool
    /// After a successful `Pagar`, switch to Inicio (no-op if already there) so the user sees order tracking.
    let onCheckoutSuccess: () -> Void
    let onPromotionsTabClick: () -> Void
    /// Set from push tap (e.g. repartidor asignado) — navigate to order tracking when non-nil.
    @Binding var pendingOpenOrderTrackingId: String?
    @Binding var pendingOpenProductId: String?
    @Binding var pendingOpenProductShopId: String?
    @Binding var pendingOpenProductName: String?
    @Binding var pendingOpenProductDiscount: Int?
    @Binding var pendingOpenShopId: String?
    @Binding var pendingOpenShopName: String?
    let tokenRefresh: ConsumerTokenRefreshService
    /// Guest browse: open phone login when cart needs an account.
    let onRequireLogin: () -> Void
    let isLoggedIn: Bool

    @Environment(\.scenePhase) private var scenePhase
    @State private var wasInBackground = false
    @State private var showCurrentAddress = false
    @State private var navigationPath: [HomeStackRoute] = []
    @State private var quickCategory: HomeQuickCategory = .all
    @State private var productPromotionDeepLinkTask: Task<Void, Never>?
    @State private var showShopSwitchAlert = false
    @State private var pendingShopPlace: FeaturedPlace?
    @State private var pendingProductRoute: ProductDetailRoute?
    @State private var pendingOpenCartAfterAddress = false
    @State private var openingShopFromPushId: String?
    @FocusState private var searchFocused: Bool

    private func openAddressForPendingCart(openCartAfter: Bool = false) {
        pendingOpenCartAfterAddress = openCartAfter
        showCurrentAddress = true
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            homeContent
                .navigationDestination(for: HomeStackRoute.self) { route in
                    switch route {
                    case .shop(let r):
                        ShopDetailScreen(
                            shopId: r.shopId,
                            shopName: r.shopName,
                            placesRepository: placesRepository,
                            httpClient: httpClient,
                            cartItemCount: viewModel.cartItemCount,
                            onBack: { popNavigation() },
                            onProductTap: { product, isAvailable, shopStatus, shopReopensLabel in
                                openProduct(
                                    ProductDetailRoute(
                                        shopProduct: product,
                                        pickupLatitude: r.pickupLatitude,
                                        pickupLongitude: r.pickupLongitude,
                                        isShopAvailableForOrders: isAvailable,
                                        shopIdFallback: r.shopId,
                                        shopStatus: shopStatus,
                                        shopReopensLabel: shopReopensLabel,
                                        shopName: r.shopName,
                                        shopType: r.shopType
                                    )
                                )
                            },
                            onAddToCart: { product, shopType, variant, quantity in
                                return viewModel.addShopProductToCart(
                                    product,
                                    pickupLatitude: r.pickupLatitude,
                                    pickupLongitude: r.pickupLongitude,
                                    shopId: r.shopId,
                                    shopType: shopType,
                                    isLoggedIn: isLoggedIn,
                                    variant: variant,
                                    quantity: quantity
                                )
                            },
                            onCartClick: {
                                pushCartIfNeeded()
                            },
                            onNeedsAddress: {
                                openAddressForPendingCart()
                            },
                            onCancelNeedsAddress: {
                                viewModel.clearPendingCartAdd()
                            },
                            onClearCart: { viewModel.clearCart() },
                            shopType: r.shopType,
                            openingHour: r.openingHour,
                            closingHour: r.closingHour,
                            openingDays: r.openingDays,
                            openingSchedules: r.openingSchedules
                        )
                    case .featuredPlaces:
                        FeaturedPlacesScreen(
                            placesRepository: placesRepository,
                            httpClient: httpClient,
                            initialPlaces: viewModel.featuredPlaces,
                            onBack: { popNavigation() },
                            onPlaceTap: { onFeaturedPlaceTap($0) }
                        )
                    case .bestSellers:
                        BestSellersScreen(
                            placesRepository: placesRepository,
                            httpClient: httpClient,
                            cartItemCount: viewModel.cartItemCount,
                            initialFeaturedPlaces: viewModel.featuredPlaces,
                            onBack: { popNavigation() },
                            onProductTap: { product, isAvailable in
                                let place = viewModel.featuredPlaces.first {
                                    $0.id == product.shopId && !$0.isService
                                }
                                openProduct(
                                    ProductDetailRoute(
                                        shopProduct: product,
                                        pickupLatitude: place?.latitude,
                                        pickupLongitude: place?.longitude,
                                        isShopAvailableForOrders: isAvailable,
                                        shopIdFallback: product.shopId,
                                        shopStatus: place?.shopStatus,
                                        shopReopensLabel: HomeShopHours.formatShopReopensLabel(
                                            shopStatus: place?.shopStatus,
                                            openingHour: place?.openingHour,
                                            openingDays: place?.openingDays ?? [],
                                            closingHour: place?.closingHour,
                                            openingSchedules: place?.openingSchedules ?? []
                                        ),
                                        shopName: place?.name,
                                        shopLogoUrl: place?.imageUrl,
                                        shopType: place?.shopType,
                                        shopRate: place?.rate ?? 0
                                    )
                                )
                            },
                            onAddToCart: { product, variant, quantity in
                                let shopId = CartShopSwitchPolicy.normalized(product.shopId) ?? ""
                                let place = viewModel.featuredPlaces.first { $0.id == shopId && !$0.isService }
                                return viewModel.addShopProductToCart(
                                    product,
                                    pickupLatitude: place?.latitude,
                                    pickupLongitude: place?.longitude,
                                    shopId: shopId,
                                    shopType: place?.shopType,
                                    isLoggedIn: isLoggedIn,
                                    variant: variant,
                                    quantity: quantity
                                )
                            },
                            onCartClick: {
                                pushCartIfNeeded()
                            },
                            onNeedsAddress: {
                                openAddressForPendingCart()
                            },
                            onCancelNeedsAddress: {
                                viewModel.clearPendingCartAdd()
                            },
                            onClearCart: { viewModel.clearCart() }
                        )
                    case .service(let serviceId):
                        ServiceDetailScreen(
                            serviceId: serviceId,
                            placesRepository: placesRepository,
                            httpClient: httpClient,
                            cartItemCount: viewModel.cartItemCount,
                            onBack: { popNavigation() },
                            onCartClick: {
                                pushCartIfNeeded()
                            },
                            onPay: { service, serviceNumber, amount in
                                let result = viewModel.addServiceToCart(
                                    service: service,
                                    serviceNumber: serviceNumber,
                                    amount: amount,
                                    isLoggedIn: isLoggedIn
                                )
                                if result == .success {
                                    openCartAfterAddingFromProduct()
                                }
                                return result
                            },
                            onNeedsAddress: {
                                openAddressForPendingCart(openCartAfter: true)
                            },
                            onCancelNeedsAddress: {
                                viewModel.clearPendingCartAdd()
                                pendingOpenCartAfterAddress = false
                            }
                        )
                        .id(serviceId)
                    case .ad(let adId):
                        AdDetailScreen(
                            adId: adId,
                            adsRepository: adsRepository,
                            httpClient: httpClient,
                            cartItemCount: viewModel.cartItemCount,
                            onBack: { popNavigation() },
                            onCartClick: {
                                pushCartIfNeeded()
                            }
                        )
                    case .product(let r):
                        ProductDetailScreen(
                            product: r,
                            placesRepository: placesRepository,
                            tokenRefresh: tokenRefresh,
                            favoritesStore: favoritesStore,
                            cartItemCount: viewModel.cartItemCount,
                            userLatitude: viewModel.deliveryLatitude,
                            userLongitude: viewModel.deliveryLongitude,
                            onBack: { popNavigation() },
                            onCartClick: {
                                pushCartIfNeeded()
                            },
                            onAddToCart: { quantity, detail, variant in
                                let result = viewModel.addProductToCart(
                                    r,
                                    quantity: quantity,
                                    detail: detail,
                                    variant: variant,
                                    isLoggedIn: isLoggedIn
                                )
                                if result == .success {
                                    openCartAfterAddingFromProduct()
                                }
                                return result
                            },
                            onNeedsAddress: {
                                openAddressForPendingCart(openCartAfter: true)
                            },
                            onCancelNeedsAddress: {
                                viewModel.clearPendingCartAdd()
                                pendingOpenCartAfterAddress = false
                            },
                            onClearCart: { viewModel.clearCart() },
                            onShopTap: { shopId, shopName, shopType in
                                openShopFromProduct(
                                    shopId: shopId,
                                    shopName: shopName,
                                    shopType: shopType,
                                    pickupLatitude: r.pickupLatitude,
                                    pickupLongitude: r.pickupLongitude
                                )
                            }
                        )
                    case .cart:
                        CartScreen(
                            viewModel: viewModel,
                            onBack: { popNavigation() },
                            isLoggedIn: isLoggedIn,
                            onRequireLogin: onRequireLogin,
                            onPay: {
                                Task {
                                    let ok = await viewModel.runCheckoutFlow()
                                    if ok {
                                        navigationPath.removeAll()
                                        onCheckoutSuccess()
                                    }
                                }
                            }
                        )
                    case .activeOrders:
                        ActiveOrdersScreen(
                            activeOrders: viewModel.activeOrders,
                            onTrackOrder: { orderId in
                                navigationPath.append(.orderTracking(orderId: orderId))
                            }
                        )
                    case .orderTracking(let orderId):
                        OrderTrackingScreen(
                            orderId: orderId,
                            orderRepository: orderRepository,
                            directionsRepository: directionsRepository,
                            http: httpClient,
                            onBack: { popNavigation() },
                            onFinish: {
                                navigationPath.removeAll()
                                Task { await viewModel.loadActiveOrder() }
                            }
                        )
                    }
                }
        }
        .onChange(of: navigationPath) { _, path in
            if !path.isEmpty {
                dismissHomeSearchKeyboard()
            }
            syncMainTabBarHiddenWithNavigation()
            CrashlyticsJourney.setScreen(path.last?.crashlyticsScreen ?? "tab_home")
        }
        .onAppear {
            syncMainTabBarHiddenWithNavigation()
        }
    }

    private func syncMainTabBarHiddenWithNavigation() {
        mainTabBarHidden = !navigationPath.isEmpty
    }

    private func dismissHomeSearchKeyboard() {
        searchFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func popNavigation() {
        if !navigationPath.isEmpty {
            navigationPath.removeLast()
        }
    }

    /// Ensures a single `.cart` on top. Avoids needing two Back taps when cart was pushed twice.
    private func pushCartIfNeeded() {
        ensureSingleCartOnTop()
    }

    /// Opens cart on top of the product so Back returns to the product (e.g. best seller from Home).
    private func openCartAfterAddingFromProduct() {
        ensureSingleCartOnTop()
    }

    private func ensureSingleCartOnTop() {
        navigationPath.removeAll { route in
            if case .cart = route { return true }
            return false
        }
        navigationPath.append(.cart)
    }

    private func openOrderTrackingIfNeeded(_ orderId: String?) {
        guard let orderId = orderId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !orderId.isEmpty else { return }
        pendingOpenOrderTrackingId = nil
        Task {
            switch await orderRepository.getOrderTracking(orderId: orderId) {
            case .success(let detail):
                guard let detail, OrderPushNavigation.canOpenTracking(status: detail.status) else {
                    navigationPath.removeAll()
                    await viewModel.loadActiveOrder()
                    return
                }
                navigationPath.append(.orderTracking(orderId: orderId))
                await viewModel.loadActiveOrder()
            case .failure:
                navigationPath.removeAll()
                await viewModel.loadActiveOrder()
            }
        }
    }

    private func scheduleOpenProductPromotionIfNeeded(
        productId: String?,
        shopId: String?,
        productName: String?,
        discountPercent: Int?
    ) {
        guard let productId = productId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !productId.isEmpty else { return }
        let trimmedShop = shopId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedShop = (trimmedShop?.isEmpty == false) ? trimmedShop : nil
        let trimmedName = productName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = (trimmedName?.isEmpty == false) ? trimmedName : nil
        let resolvedDiscount = discountPercent.map { max(1, min(100, $0)) }

        pendingOpenProductId = nil
        pendingOpenProductShopId = nil
        pendingOpenProductName = nil
        pendingOpenProductDiscount = nil

        if navigationPath.contains(where: { route in
            if case .product(let r) = route { return r.id == productId }
            return false
        }) {
            return
        }

        productPromotionDeepLinkTask?.cancel()
        productPromotionDeepLinkTask = Task { @MainActor in
            await tokenRefresh.refreshAccessTokenOnForeground()
            var waits = 0
            while viewModel.isLoading && waits < 40 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                waits += 1
            }
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            if navigationPath.contains(where: { route in
                if case .product(let r) = route { return r.id == productId }
                return false
            }) {
                return
            }
            let route = ProductDetailRoute(
                promotionPush: productId,
                shopId: resolvedShop,
                productName: resolvedName,
                discountPercent: resolvedDiscount,
                isShopAvailableForOrders: HomeShopHours.isProductShopAvailableForOrders(
                    shopId: resolvedShop,
                    featuredPlaces: viewModel.featuredPlaces
                ),
                featuredPlaces: viewModel.featuredPlaces
            )
            openProduct(route)
        }
    }

    private var homeContent: some View {
        Group {
            if let err = viewModel.errorMessage, viewModel.featuredPlaces.isEmpty, !viewModel.isLoading {
                if isHomeConnectionErrorMessage(err) {
                    HomeConnectionErrorState(onRetry: { viewModel.loadHome() })
                } else {
                    HomeConnectionErrorState(
                        title: "No se pudo cargar",
                        message: err,
                        onRetry: { viewModel.loadHome() }
                    )
                }
            } else if viewModel.isLoading && viewModel.featuredPlaces.isEmpty {
                ProgressView()
                    .tint(HomePalette.primary)
            } else {
                content
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HomeScreenPalette.screenBackground)
        .onAppear {
            if viewModel.featuredPlaces.isEmpty && viewModel.bestSellerProducts.isEmpty {
                viewModel.loadInitial()
            } else {
                Task { await viewModel.refreshOnForeground() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                wasInBackground = true
            } else if phase == .active && wasInBackground {
                wasInBackground = false
                Task { await viewModel.refreshOnForeground() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: DobbyOrderRealtime.orderChangedNotification)) { _ in
            Task { await viewModel.loadActiveOrder() }
        }
        .onChange(of: pendingOpenOrderTrackingId) { _, orderId in
            openOrderTrackingIfNeeded(orderId)
        }
        .onChange(of: pendingOpenShopId) { _, shopId in
            openRestaurantFromPush(shopId: shopId, shopName: pendingOpenShopName)
        }
        .onChange(of: pendingOpenProductId) { _, productId in
            scheduleOpenProductPromotionIfNeeded(
                productId: productId,
                shopId: pendingOpenProductShopId,
                productName: pendingOpenProductName,
                discountPercent: pendingOpenProductDiscount
            )
        }
        .onAppear {
            openOrderTrackingIfNeeded(pendingOpenOrderTrackingId)
            openRestaurantFromPush(shopId: pendingOpenShopId, shopName: pendingOpenShopName)
            scheduleOpenProductPromotionIfNeeded(
                productId: pendingOpenProductId,
                shopId: pendingOpenProductShopId,
                productName: pendingOpenProductName,
                discountPercent: pendingOpenProductDiscount
            )
        }
        .fullScreenCover(isPresented: $showCurrentAddress, onDismiss: {
            if !viewModel.hasValidDeliveryAddress {
                viewModel.clearPendingCartAdd()
                pendingOpenCartAfterAddress = false
            }
        }) {
            NavigationStack {
                CurrentAddressScreen(
                    placesAutocompleteRepository: placesAutocompleteRepository,
                    userAddressRepository: userAddressRepository,
                    httpClient: httpClient,
                    onDefaultAddressUpdated: {
                        Task {
                            let result = await viewModel.resumePendingCartAddIfPossible()
                            showCurrentAddress = false
                            if result == .success, pendingOpenCartAfterAddress {
                                pendingOpenCartAfterAddress = false
                                openCartAfterAddingFromProduct()
                            } else {
                                pendingOpenCartAfterAddress = false
                            }
                        }
                    },
                    isLoggedIn: isLoggedIn,
                    onRequireLogin: {
                        viewModel.clearPendingCartAdd()
                        pendingOpenCartAfterAddress = false
                        showCurrentAddress = false
                        onRequireLogin()
                    }
                )
            }
        }
        .alert("¿Cambiar de tienda?", isPresented: $showShopSwitchAlert) {
            Button("Cancelar", role: .cancel) {
                pendingShopPlace = nil
                pendingProductRoute = nil
            }
            Button("Continuar", role: .destructive) {
                viewModel.clearCart()
                if let place = pendingShopPlace {
                    navigateToShop(place)
                }
                if let route = pendingProductRoute {
                    navigationPath.append(.product(route))
                }
                pendingShopPlace = nil
                pendingProductRoute = nil
            }
        } message: {
            Text("Si entras a otra tienda perderás los productos de tu carrito actual.")
        }
    }

    private func openRestaurantFromPush(shopId: String?, shopName: String?) {
        guard let shopId = shopId?.trimmingCharacters(in: .whitespacesAndNewlines), !shopId.isEmpty else { return }
        if openingShopFromPushId == shopId { return }
        if navigationPath.contains(where: { route in
            if case .shop(let r) = route { return r.shopId == shopId }
            return false
        }) {
            pendingOpenShopId = nil
            pendingOpenShopName = nil
            return
        }
        openingShopFromPushId = shopId
        let trimmedName = shopName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = (trimmedName?.isEmpty == false) ? trimmedName! : "Restaurante"
        pendingOpenShopId = nil
        pendingOpenShopName = nil
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            openingShopFromPushId = nil
            guard !navigationPath.contains(where: { route in
                if case .shop(let r) = route { return r.shopId == shopId }
                return false
            }) else { return }
            let place = FeaturedPlace(
                id: shopId,
                name: name,
                imageUrl: nil,
                typeLabel: "Restaurante",
                isService: false,
                shopType: "RESTAURANT",
                serviceCategory: nil,
                rate: 0,
                openingHour: nil,
                closingHour: nil,
                openingDays: [],
                openingSchedules: [],
                latitude: nil,
                longitude: nil,
                shopStatus: nil
            )
            if viewModel.needsShopSwitchConfirmationIfKnown(for: shopId) {
                pendingShopPlace = place
                showShopSwitchAlert = true
            } else {
                navigateToShop(place)
            }
        }
    }

    private func navigateToShop(_ place: FeaturedPlace) {
        navigationPath.append(
            .shop(
                ShopDetailRoute(
                    shopId: place.id,
                    shopName: place.name,
                    pickupLatitude: place.latitude,
                    pickupLongitude: place.longitude,
                    shopType: place.shopType,
                    openingHour: place.openingHour,
                    closingHour: place.closingHour,
                    openingDays: place.openingDays,
                    openingSchedules: place.openingSchedules
                )
            )
        )
    }

    private func openShopFromProduct(
        shopId: String,
        shopName: String,
        shopType: String?,
        pickupLatitude: Double?,
        pickupLongitude: Double?
    ) {
        let id = CartShopSwitchPolicy.normalized(shopId) ?? shopId
        if let idx = navigationPath.lastIndex(where: {
            if case .shop(let route) = $0 { return route.shopId == id }
            return false
        }) {
            navigationPath = Array(navigationPath.prefix(idx + 1))
            return
        }
        let place = viewModel.featuredPlaces.first { $0.id == id && !$0.isService }
        navigationPath.append(
            .shop(
                ShopDetailRoute(
                    shopId: id,
                    shopName: shopName.isEmpty ? (place?.name ?? "Tienda") : shopName,
                    pickupLatitude: pickupLatitude ?? place?.latitude,
                    pickupLongitude: pickupLongitude ?? place?.longitude,
                    shopType: shopType ?? place?.shopType,
                    openingHour: place?.openingHour,
                    closingHour: place?.closingHour,
                    openingDays: place?.openingDays ?? [],
                    openingSchedules: place?.openingSchedules ?? []
                )
            )
        )
    }

    private func openProduct(_ route: ProductDetailRoute) {
        if viewModel.needsShopSwitchConfirmationIfKnown(for: route.shopId) {
            pendingProductRoute = route
            showShopSwitchAlert = true
            return
        }
        navigationPath.append(.product(route))
    }

    private func onFeaturedPlaceTap(_ place: FeaturedPlace) {
        if place.isService {
            navigationPath.append(.service(serviceId: place.id))
            return
        }
        if viewModel.needsShopSwitchConfirmation(for: place.id) {
            pendingShopPlace = place
            showShopSwitchAlert = true
        } else {
            navigateToShop(place)
        }
    }

    private var content: some View {
        let screenW = UIScreen.main.bounds.width
        let featuredCardWidth = HomeLayoutConstants.featuredCardWidth(screenWidth: screenW)
        let productWidth = HomeLayoutConstants.productCardWidth(featuredWidth: featuredCardWidth)

        let query = viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let categoryPlaces = filterPlacesByCategory(viewModel.featuredPlaces, category: quickCategory)
        let filteredPlaces = categoryPlaces.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        let categoryProducts = filterProductsByCategory(
            viewModel.bestSellerProducts,
            places: viewModel.featuredPlaces,
            category: quickCategory
        )
        let filteredProducts = categoryProducts.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        let destacadosPreview = Array(filteredPlaces.prefix(HomeLayoutConstants.destacadosPreviewLimit))
        let bestSellersPreview = Array(filteredProducts.prefix(HomeLayoutConstants.bestSellersPreviewLimit))
        let restaurantsOnly = filteredPlaces.filter { !$0.isService && ($0.shopType == "RESTAURANT" || $0.shopType == nil) }
        let servicesOnly = filteredPlaces.filter(\.isService)

        return VStack(spacing: 0) {
            if let warn = viewModel.warningMessage {
                warningBanner(warn)
            }

            HomeAddressSearchHeader(
                addressLabel: viewModel.addressLabel,
                address: viewModel.address,
                searchQuery: $viewModel.searchQuery,
                searchFocused: $searchFocused,
                onAddressClick: {
                    dismissHomeSearchKeyboard()
                    showCurrentAddress = true
                },
                cartItemCount: viewModel.cartItemCount,
                onCartClick: navigationPath.isEmpty ? {
                    dismissHomeSearchKeyboard()
                    pushCartIfNeeded()
                } : nil
            ) {
                if viewModel.addressFetchCompleted,
                   viewModel.needsDeliveryAddressCallout,
                   viewModel.warningMessage == nil {
                    DeliveryAddressCalloutView(onTap: { showCurrentAddress = true })
                        .padding(.horizontal, 13)
                        .padding(.top, 0)
                        .padding(.bottom, 4)
                }
            }

            HomeCategoryRow(selected: quickCategory) { category in
                dismissHomeSearchKeyboard()
                quickCategory = category
            }
            .padding(.top, 4)
            .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !viewModel.activeOrders.isEmpty {
                        ActiveOrdersHomeSectionView(
                            activeOrders: viewModel.activeOrders,
                            onTrackOrder: { orderId in
                                navigationPath.append(.orderTracking(orderId: orderId))
                            },
                            onMultipleOrdersTap: {
                                navigationPath.append(.activeOrders)
                            }
                        )
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                    }

                    if !destacadosPreview.isEmpty {
                        HomeSectionHeader(title: "Destacados")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(destacadosPreview) { place in
                                    HomeFeaturedPlaceCard(
                                        place: place,
                                        width: featuredCardWidth,
                                        onTap: { onFeaturedPlaceTap(place) }
                                    )
                                }
                                HomeFeaturedSeeMoreCard(width: featuredCardWidth) {
                                    navigationPath.append(.featuredPlaces)
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 4)
                        }
                        .background(DobbyPureScale.pure)
                        .padding(.bottom, 10)
                    }

                    if !bestSellersPreview.isEmpty {
                        HomeSectionHeader(title: "Más vendidos")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(bestSellersPreview) { product in
                                    Button {
                                        openProduct(
                                            ProductDetailRoute(
                                                bestSeller: product,
                                                featuredPlaces: viewModel.featuredPlaces
                                            )
                                        )
                                    } label: {
                                        UniversalProductCard(product: product, width: productWidth)
                                    }
                                    .buttonStyle(.plain)
                                }
                                HomeProductSeeMoreCard(width: productWidth, onTap: {
                                    navigationPath.append(.bestSellers)
                                })
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 4)
                        }
                        .background(DobbyPureScale.pure)
                        .padding(.bottom, 10)
                    }

                    if !query.isEmpty && filteredPlaces.isEmpty && filteredProducts.isEmpty {
                        Text("Sin resultados para \"\(query)\"")
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 20)
                            .padding(.top, 24)
                    }

                    if viewModel.ads.isEmpty {
                        HomePromoBanner()
                    }

                    if !viewModel.ads.isEmpty {
                        AdsCarousel(
                            slides: AdCarouselSlide.weighted(from: viewModel.ads),
                            onAdTap: { adId in
                                viewModel.recordAdClick(adId: adId)
                                navigationPath.append(.ad(adId: adId))
                            }
                        )
                    }

                    if !restaurantsOnly.isEmpty {
                        HomeSectionHeader(title: "Restaurantes populares")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(restaurantsOnly) { place in
                                    HomeFeaturedPlaceCard(
                                        place: place,
                                        width: featuredCardWidth,
                                        onTap: { onFeaturedPlaceTap(place) }
                                    )
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                        }
                        .background(DobbyPureScale.pure)
                        .padding(.bottom, 20)
                    }

                    if !servicesOnly.isEmpty {
                        HomeSectionHeader(title: "Servicios destacados")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(servicesOnly) { place in
                                    HomeServicePlaceRow(place: place) {
                                        onFeaturedPlaceTap(place)
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                        }
                        .background(DobbyPureScale.pure)
                        .padding(.bottom, 8)
                    }

                    Color.clear.frame(height: 8 + HomeLayoutConstants.mainTabContentBottomInset)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DobbyPureScale.pure)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .simultaneousGesture(
                TapGesture().onEnded { dismissHomeSearchKeyboard() }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DobbyPureScale.pure)
            .refreshable {
                await viewModel.refresh()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HomeScreenPalette.screenBackground)
    }

    private func warningBanner(_ msg: String) -> some View {
        HStack {
            Text(msg)
                .font(.caption)
                .foregroundStyle(DobbyBrandColor.dark)
            Spacer(minLength: 8)
            Button("Cerrar") {
                viewModel.clearWarningMessage()
            }
            .font(.caption.weight(.semibold))
        }
        .padding(12)
        .background(DobbyBrandColor.warningBackground)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

// MARK: - Add address callout (parity with Android `DeliveryAddressCallout`)

/// Tail on **top**, tip biased to the left (mirror of the previous right layout).
private struct CalloutTriangleUp: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let tipX = rect.width * 0.22
        p.move(to: CGPoint(x: tipX, y: 0))
        p.addLine(to: CGPoint(x: 0, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct DeliveryAddressCalloutView: View {
    private static let blue = DobbyBrandColor.primary
    let onTap: () -> Void
    @State private var bobUp = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                Color.clear.frame(height: 10)
                CalloutTriangleUp()
                    .fill(Self.blue)
                    .frame(width: 22, height: 10)
                    .padding(.leading, 16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 5) {
                Text("Añade tu dirección de entrega")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white.opacity(0.95))
                Text("Toca aquí para agregar una dirección y descubrir qué restaurantes pueden entregarte")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(Self.blue)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onTapGesture(perform: onTap)
        }
        .offset(y: bobUp ? -7 : 0)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) {
                bobUp = true
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Añade tu dirección de entrega. Toca para abrir el mapa y guardarla.")
    }
}

// MARK: - Ads (paridad con Android `LazyRow` + auto-scroll ~ViewPager)

private struct AdsCarousel: View {
    let slides: [AdCarouselSlide]
    let onAdTap: (String) -> Void
    @State private var visibleSlideId: String?

    private let cardHeight: CGFloat = 160
    private let autoAdvanceNanos: UInt64 = 2_000_000_000

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(slides) { slide in
                    Button {
                        onAdTap(slide.ad.id)
                    } label: {
                        adPageView(ad: slide.ad)
                    }
                    .buttonStyle(.plain)
                    .containerRelativeFrame(.horizontal, count: 1, spacing: 12)
                    .id(slide.id)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $visibleSlideId)
        .frame(height: cardHeight)
        .padding(.vertical, 12)
        .onAppear {
            if visibleSlideId == nil { visibleSlideId = slides.first?.id }
        }
        .task(id: slides.map(\.id).joined(separator: "|")) {
            guard !slides.isEmpty else { return }
            if visibleSlideId == nil || !slides.contains(where: { $0.id == visibleSlideId }) {
                visibleSlideId = slides.first?.id
            }
            guard slides.count > 1 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: autoAdvanceNanos)
                guard let current = visibleSlideId,
                      let idx = slides.firstIndex(where: { $0.id == current }) else {
                    visibleSlideId = slides.first?.id
                    continue
                }
                let nextIdx = (idx + 1) % slides.count
                withAnimation(.easeInOut(duration: 0.45)) {
                    visibleSlideId = slides[nextIdx].id
                }
            }
        }
    }

    @ViewBuilder
    private func adPageView(ad: Ad) -> some View {
        LoadingRemoteImage(urlString: ad.imageUrl) {
            adPlaceholderMonogram(ad: ad)
        }
        .frame(height: cardHeight)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 4, x: 0, y: 2)
    }

    private func adPlaceholderMonogram(ad: Ad) -> some View {
        Text(String(ad.name.prefix(1)).uppercased())
            .font(.largeTitle.weight(.medium))
            .foregroundStyle(.secondary)
    }
}
