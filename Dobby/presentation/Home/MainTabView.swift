//
//  MainTabView.swift
//  Dobby
//

import SwiftUI

enum MainTab: Hashable {
    case home
    case promotions
    case favorites
    case profile
}

private enum MainPalette {
    static let primary = DobbyBrandColor.primary
    static let barBackground = DobbyBrandColor.light
}

struct MainTabView: View {
    let onLogout: () -> Void
    let onRequireLogin: () -> Void
    private let placesRepository: PlacesRepository
    private let adsRepository: AdsRepository
    private let userAddressRepository: UserAddressRepository
    private let placesAutocompleteRepository: PlacesAutocompleteRepository
    private let orderRepository: OrderRepository
    private let directionsRepository: DirectionsRepository
    private let httpClient: DobbyHTTPClient
    private let tokenRefresh: ConsumerTokenRefreshService
    private let authRepository: AuthRepository

    @Environment(\.scenePhase) private var scenePhase
    @State private var proactiveRefreshTask: Task<Void, Never>?

    @State private var tab: MainTab = .home
    @State private var pendingOpenOrderTrackingId: String?
    @State private var pendingOpenProductId: String?
    @State private var pendingOpenProductShopId: String?
    @State private var pendingOpenProductName: String?
    @State private var pendingOpenProductDiscount: Int?
    @State private var pendingOpenShopId: String?
    @State private var pendingOpenShopName: String?
    /// When `true`, a pushed screen on Home (e.g. shop detail) is active — hide the floating tab bar.
    @State private var homeHidesFloatingTabBar = false
    /// When `true`, product detail or cart is visible on the Promotions tab — hide the floating tab bar.
    @State private var promotionsHidesFloatingTabBar = false
    /// When `true`, product detail or cart is visible on the Favorites tab — hide the floating tab bar.
    @State private var favoritesHidesFloatingTabBar = false
    /// When `true`, order history or tracking is visible on the Profile tab — hide the floating tab bar.
    @State private var profileHidesFloatingTabBar = false
    @State private var homeViewModel: HomeTabViewModel
    @State private var promotionsViewModel: PromotionsTabViewModel
    @State private var favoritesStore: FavoritesStore
    @State private var profileViewModel: ProfileTabViewModel

    init(deps: AppDependencies, onLogout: @escaping () -> Void, onRequireLogin: @escaping () -> Void) {
        self.onLogout = onLogout
        self.onRequireLogin = onRequireLogin
        self.placesRepository = deps.placesRepository
        self.adsRepository = deps.adsRepository
        self.userAddressRepository = deps.userAddressRepository
        self.placesAutocompleteRepository = deps.placesAutocompleteRepository
        self.orderRepository = deps.orderRepository
        self.directionsRepository = deps.directionsRepository
        self.httpClient = deps.httpClient
        self.tokenRefresh = deps.tokenRefresh
        self.authRepository = deps.authRepository
        let cartStore = CartLocalStore(container: CartSwiftDataStack.sharedContainer)
        let favoritesLocal = FavoritesLocalStore(container: CartSwiftDataStack.sharedContainer)
        _favoritesStore = State(initialValue: FavoritesStore(local: favoritesLocal))
        _profileViewModel = State(
            initialValue: ProfileTabViewModel(
                profileRepository: deps.profileRepository,
                authRepository: deps.authRepository,
                http: deps.httpClient
            )
        )
        _homeViewModel = State(
            initialValue: HomeTabViewModel(
                placesRepository: deps.placesRepository,
                adsRepository: deps.adsRepository,
                userAddressRepository: deps.userAddressRepository,
                orderRepository: deps.orderRepository,
                deliveryPricingConfigRepository: deps.deliveryPricingConfigRepository,
                http: deps.httpClient,
                cartLocalStore: cartStore
            )
        )
        _promotionsViewModel = State(
            initialValue: PromotionsTabViewModel(
                placesRepository: deps.placesRepository,
                http: deps.httpClient
            )
        )
    }

    var body: some View {
        @Bindable var homeViewModel = homeViewModel
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .home:
                    HomeTabScreen(
                        viewModel: homeViewModel,
                        placesRepository: placesRepository,
                        adsRepository: adsRepository,
                        favoritesStore: favoritesStore,
                        userAddressRepository: userAddressRepository,
                        placesAutocompleteRepository: placesAutocompleteRepository,
                        orderRepository: orderRepository,
                        directionsRepository: directionsRepository,
                        httpClient: httpClient,
                        mainTabBarHidden: $homeHidesFloatingTabBar,
                        onCheckoutSuccess: { tab = .home },
                        onPromotionsTabClick: { tab = .promotions },
                        pendingOpenOrderTrackingId: $pendingOpenOrderTrackingId,
                        pendingOpenProductId: $pendingOpenProductId,
                        pendingOpenProductShopId: $pendingOpenProductShopId,
                        pendingOpenProductName: $pendingOpenProductName,
                        pendingOpenProductDiscount: $pendingOpenProductDiscount,
                        pendingOpenShopId: $pendingOpenShopId,
                        pendingOpenShopName: $pendingOpenShopName,
                        tokenRefresh: tokenRefresh,
                        onRequireLogin: onRequireLogin,
                        isLoggedIn: authRepository.isLoggedIn
                    )
                case .promotions:
                    PromotionsTabScreen(
                        placesRepository: placesRepository,
                        placesAutocompleteRepository: placesAutocompleteRepository,
                        userAddressRepository: userAddressRepository,
                        httpClient: httpClient,
                        favoritesStore: favoritesStore,
                        promotionsViewModel: promotionsViewModel,
                        homeViewModel: homeViewModel,
                        mainTabBarHidden: $promotionsHidesFloatingTabBar,
                        onCheckoutSuccess: { tab = .home },
                        isLoggedIn: authRepository.isLoggedIn,
                        onRequireLogin: onRequireLogin
                    )
                case .favorites:
                    FavoritesTabScreen(
                        placesRepository: placesRepository,
                        placesAutocompleteRepository: placesAutocompleteRepository,
                        userAddressRepository: userAddressRepository,
                        httpClient: httpClient,
                        favoritesStore: favoritesStore,
                        homeViewModel: homeViewModel,
                        mainTabBarHidden: $favoritesHidesFloatingTabBar,
                        onCheckoutSuccess: { tab = .home },
                        isLoggedIn: authRepository.isLoggedIn,
                        onRequireLogin: onRequireLogin
                    )
                case .profile:
                    ProfileTabScreen(
                        viewModel: profileViewModel,
                        favoritesCount: favoritesStore.products.count,
                        orderRepository: orderRepository,
                        directionsRepository: directionsRepository,
                        httpClient: httpClient,
                        mainTabBarHidden: $profileHidesFloatingTabBar,
                        onGoHome: { tab = .home },
                        onLogout: onLogout,
                        onRequireLogin: onRequireLogin
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if shouldShowFloatingTabBar {
                FloatingTabBar(selection: $tab)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .background(Color.white)
        .fullScreenCover(isPresented: $homeViewModel.isCheckoutLoading) {
            PlaceOrderLoadingView()
        }
        .animation(.easeInOut(duration: 0.2), value: shouldShowFloatingTabBar)
        .onAppear {
            CrashlyticsJourney.setScreen("tab_\(tab)")
        }
        .onChange(of: tab) { _, newTab in
            CrashlyticsJourney.setScreen("tab_\(newTab)")
        }
        .onReceive(NotificationCenter.default.publisher(for: DobbyOrderRealtime.openOrderTrackingNotification)) { notification in
            let orderId = (notification.userInfo?["order_id"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let orderId, !orderId.isEmpty else { return }
            tab = .home
            pendingOpenOrderTrackingId = orderId
        }
        .onReceive(NotificationCenter.default.publisher(for: DobbyOrderRealtime.openProductPromotionNotification)) { notification in
            openProductPromotionFromPush(notification.userInfo)
        }
        .onReceive(NotificationCenter.default.publisher(for: DobbyOrderRealtime.openShopNotification)) { notification in
            _ = DobbyOrderRealtime.PendingShop.consume()
            openShopFromPush(notification.userInfo)
        }
        .task {
            await tokenRefresh.refreshAccessTokenOnForeground()
            if let pending = DobbyOrderRealtime.PendingProductPromotion.consume() {
                tab = .home
                pendingOpenProductId = pending.productId
                pendingOpenProductShopId = pending.shopId
                pendingOpenProductName = pending.productName
                pendingOpenProductDiscount = pending.discountPercent
            }
            if let pending = DobbyOrderRealtime.PendingShop.consume() {
                tab = .home
                pendingOpenShopId = pending.shopId
                pendingOpenShopName = pending.shopName
            }
        }
        .onChange(of: scenePhase) { _, phase in
            proactiveRefreshTask?.cancel()
            proactiveRefreshTask = nil
            guard phase == .active else { return }
            proactiveRefreshTask = Task {
                await tokenRefresh.refreshAccessTokenOnForeground()
                while !Task.isCancelled {
                    await tokenRefresh.refreshIfAccessTokenExpiringSoon()
                    try? await Task.sleep(nanoseconds: 3 * 60 * 1_000_000_000)
                }
            }
        }
    }

    /// Tab bar only on root tab screens; hidden while Home or Promotions has a secondary screen pushed.
    private func openProductPromotionFromPush(_ userInfo: [AnyHashable: Any]?) {
        let productId = (userInfo?["product_id"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let productId, !productId.isEmpty else { return }
        tab = .home
        pendingOpenProductId = productId
        let shopId = (userInfo?["shop_id"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        pendingOpenProductShopId = shopId?.isEmpty == false ? shopId : nil
        let name = (userInfo?["product_name"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        pendingOpenProductName = name?.isEmpty == false ? name : nil
        if let raw = userInfo?["discount"] as? String, let pct = Int(raw) {
            pendingOpenProductDiscount = max(1, min(100, pct))
        } else {
            pendingOpenProductDiscount = nil
        }
    }

    private func openShopFromPush(_ userInfo: [AnyHashable: Any]?) {
        let shopId = (userInfo?["shop_id"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let shopId, !shopId.isEmpty else { return }
        tab = .home
        pendingOpenShopId = shopId
        let name = (userInfo?["shop_name"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        pendingOpenShopName = name?.isEmpty == false ? name : nil
    }

    private var shouldShowFloatingTabBar: Bool {
        switch tab {
        case .home:
            return !homeHidesFloatingTabBar
        case .promotions:
            return !promotionsHidesFloatingTabBar
        case .favorites:
            return !favoritesHidesFloatingTabBar
        case .profile:
            return !profileHidesFloatingTabBar
        }
    }
}

private struct FloatingTabBar: View {
    @Binding var selection: MainTab

    var body: some View {
        HStack(spacing: 0) {
            tabButton(.home, label: "Inicio", systemImage: "house.fill")
            tabButton(.promotions, label: "Promociones", systemImage: "tag.fill")
            tabButton(.favorites, label: "Favoritos", systemImage: "heart.fill")
            tabButton(.profile, label: "Perfil", systemImage: "person.fill")
        }
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(MainPalette.barBackground)
                .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        )
    }

    private func tabButton(_ tab: MainTab, label: String, systemImage: String) -> some View {
        Button {
            selection = tab
        } label: {
            VStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 20))
                Text(label)
                    .font(.caption2)
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(selection == tab ? MainPalette.primary : Color.secondary)
        }
        .buttonStyle(.plain)
    }
}

private struct TabPlaceholderScreen: View {
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Text(title)
                .font(.title2.weight(.semibold))
                .foregroundStyle(MainPalette.primary)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
    }
}

