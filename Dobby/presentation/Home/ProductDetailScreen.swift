//
//  ProductDetailScreen.swift
//  Dobby
//

import SwiftUI

private enum ProductDetailPalette {
    static let mutedText = Color(red: 0.42, green: 0.45, blue: 0.50)
    static let ratingPillBg = Color(red: 0.95, green: 0.96, blue: 0.97)
    static let quantityPillBg = Color(red: 0.95, green: 0.96, blue: 0.97)
    static let closedGray = Color(red: 0.42, green: 0.45, blue: 0.50)
    static let promoOrange = Color(red: 1, green: 0.54, blue: 0.24)
    static let divider = Color(red: 0.91, green: 0.91, blue: 0.93)
}

private let cardOverlap: CGFloat = 24

struct ProductDetailScreen: View {
    let product: ProductDetailRoute
    let placesRepository: PlacesRepository
    var tokenRefresh: ConsumerTokenRefreshService? = nil
    let favoritesStore: FavoritesStore
    let cartItemCount: Int
    let userLatitude: Double?
    let userLongitude: Double?
    let onBack: () -> Void
    let onCartClick: () -> Void
    let onAddToCart: (Int, ProductDetail?, ProductVariant?) -> AddToCartResult
    var onNeedsAddress: () -> Void = {}
    var onCancelNeedsAddress: () -> Void = {}
    var onClearCart: () -> Void = {}
    var onShopTap: ((String, String, String?) -> Void)? = nil

    @State private var quantity = 1
    @State private var selectedVariantId = ""
    @State private var selectedOptionIds: [String] = []
    @State private var expandedComboGroupId: String? = nil
    @State private var loadedDetail: ProductDetail?
    @State private var detailFetchFinished = false
    @State private var imagePage = 0
    @State private var showCarWashSingleProductAlert = false
    @State private var showAddressRequiredForCartAlert = false
    @State private var showShopSwitchAlert = false
    @State private var shopAvailableOverride: Bool?
    @State private var shopStatusOverride: String?
    @State private var shopReopensOverride: String?
    @State private var shopNameOverride: String?
    @State private var shopLogoOverride: String?
    @State private var shopTypeOverride: String?
    @State private var shopRateOverride: Float?
    @State private var shopRatingCountOverride: Int?
    @State private var showClosedTopBanner = false

    init(
        product: ProductDetailRoute,
        placesRepository: PlacesRepository,
        tokenRefresh: ConsumerTokenRefreshService? = nil,
        favoritesStore: FavoritesStore,
        cartItemCount: Int,
        userLatitude: Double? = nil,
        userLongitude: Double? = nil,
        onBack: @escaping () -> Void,
        onCartClick: @escaping () -> Void,
        onAddToCart: @escaping (Int, ProductDetail?, ProductVariant?) -> AddToCartResult,
        onNeedsAddress: @escaping () -> Void = {},
        onCancelNeedsAddress: @escaping () -> Void = {},
        onClearCart: @escaping () -> Void = {},
        onShopTap: ((String, String, String?) -> Void)? = nil
    ) {
        self.product = product
        self.placesRepository = placesRepository
        self.tokenRefresh = tokenRefresh
        self.favoritesStore = favoritesStore
        self.cartItemCount = cartItemCount
        self.userLatitude = userLatitude
        self.userLongitude = userLongitude
        self.onBack = onBack
        self.onCartClick = onCartClick
        self.onAddToCart = onAddToCart
        self.onNeedsAddress = onNeedsAddress
        self.onCancelNeedsAddress = onCancelNeedsAddress
        self.onClearCart = onClearCart
        self.onShopTap = onShopTap
    }

    private var displayProduct: ProductDetailRoute {
        if let detail = loadedDetail {
            return ProductDetailRoute(
                detail: detail,
                pickupLatitude: product.pickupLatitude,
                pickupLongitude: product.pickupLongitude,
                shopId: product.shopId,
                isShopAvailableForOrders: effectiveShopAvailable,
                shopStatus: effectiveShopStatus,
                shopReopensLabel: effectiveShopReopens
            )
        }
        return product
    }

    private var effectiveShopAvailable: Bool {
        shopAvailableOverride ?? product.isShopAvailableForOrders
    }

    private var effectiveShopStatus: String? {
        shopStatusOverride ?? product.shopStatus
    }

    private var effectiveShopReopens: String? {
        shopReopensOverride ?? product.shopReopensLabel
    }

    private var showInitialLoading: Bool {
        product.isPromotionPushStub && !detailFetchFinished && loadedDetail == nil
    }

    private var imageUrls: [String] {
        if let detail = loadedDetail, !detail.imageUrls.isEmpty {
            return detail.imageUrls
        }
        if let url = product.imageUrl { return [url] }
        return []
    }

    private var validDiscount: Int {
        max(0, min(100, displayProduct.discount))
    }

    private var showPromotion: Bool {
        displayProduct.hasPromotion && validDiscount > 0
    }

    private var displayVariants: [ProductVariant] {
        loadedDetail?.variants ?? []
    }

    private var showVariants: Bool {
        displayVariants.count > 1 && !CartCarWashSingleProductPolicy.isCarWash(loadedDetail?.shopType)
    }

    private var selectedVariant: ProductVariant? {
        guard showVariants else { return nil }
        return displayVariants.first(where: { $0.id == selectedVariantId })
            ?? displayVariants.min(by: { $0.price < $1.price })
    }

    private var optionExtras: Double {
        ComboCart.chargedExtra(groups: displayGroups, selected: selectedOptionIds)
    }

    private var listPrice: Double {
        (selectedVariant?.price ?? displayProduct.price) + optionExtras
    }

    private var discountedPrice: Double {
        showPromotion ? listPrice * (1 - Double(validDiscount) / 100) : listPrice
    }

    private var lineTotal: Double {
        discountedPrice * Double(quantity)
    }

    private var deliveryEtaLabel: String {
        DeliveryEtaEstimator.estimateLabelForPickup(
            userLatitude: userLatitude,
            userLongitude: userLongitude,
            pickupLatitude: product.pickupLatitude,
            pickupLongitude: product.pickupLongitude
        )
    }

    private var displayDescription: String? {
        let fromApi = loadedDetail?.description?.trimmingCharacters(in: .whitespacesAndNewlines)
        let fromRoute = product.description?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let fromApi, !fromApi.isEmpty { return fromApi }
        if let fromRoute, !fromRoute.isEmpty { return fromRoute }
        return nil
    }

    private var displayGroups: [ProductOptionGroup] {
        loadedDetail?.optionGroups ?? []
    }

    private var comboReady: Bool {
        ComboCart.isComplete(groups: displayGroups, selected: selectedOptionIds)
    }

    private var comboVariantForCart: ProductVariant? {
        guard !displayGroups.isEmpty, comboReady else { return nil }
        let choices = ComboCart.choices(groups: displayGroups, selected: selectedOptionIds)
        let servingId = showVariants ? selectedVariant?.id : nil
        let sizeName = showVariants ? selectedVariant?.name : nil
        let summary = [sizeName, ComboCart.summary(choices)]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        return ProductVariant(
            id: ComboCart.encode(choices, servingId: servingId),
            name: summary,
            price: (selectedVariant?.price ?? displayProduct.price) + optionExtras
        )
    }

    private var canAddToCart: Bool {
        quantity > 0 && effectiveShopAvailable && comboReady && (loadedDetail != nil || !product.isPromotionPushStub)
    }

    private var isFavorite: Bool {
        favoritesStore.isFavorite(productId: product.id)
    }

    private var effectiveShopId: String? {
        CartShopSwitchPolicy.normalized(loadedDetail?.shopId)
            ?? CartShopSwitchPolicy.normalized(product.shopId)
    }

    private var displayShopName: String? {
        let raw = shopNameOverride ?? loadedDetail?.shopName ?? product.shopName
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private var displayShopLogoUrl: String? {
        shopLogoOverride ?? loadedDetail?.shopLogoUrl ?? product.shopLogoUrl
    }

    private var displayShopType: String? {
        CartShopSwitchPolicy.normalized(shopTypeOverride)
            ?? CartShopSwitchPolicy.normalized(loadedDetail?.shopType)
            ?? CartShopSwitchPolicy.normalized(product.shopType)
    }

    private var displayShopRate: Float {
        shopRateOverride ?? loadedDetail?.shopRate ?? product.shopRate
    }

    private var displayShopRatingCount: Int {
        shopRatingCountOverride ?? loadedDetail?.shopRatingCount ?? product.shopRatingCount
    }

    private var shopTypeSubtitle: String {
        PlaceLabels.shopTypeLabelEs(displayShopType)
    }

    private var canOpenShop: Bool {
        onShopTap != nil && effectiveShopId != nil && displayShopName != nil
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.white.ignoresSafeArea()

            if showInitialLoading {
                ProgressView()
                    .tint(DobbyBrandColor.primary)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        heroSection
                        infoCard
                            .offset(y: -cardOverlap)
                            .padding(.bottom, 100)
                    }
                }
            }

            bottomActionBar
        }
        .overlay(alignment: .top) {
            ShopClosedTopBanner(
                reopensLabel: effectiveShopReopens,
                shopStatus: effectiveShopStatus,
                isPresented: $showClosedTopBanner
            )
        }
        .navigationBarHidden(true)
        .task(id: product.id) {
            shopAvailableOverride = nil
            shopStatusOverride = nil
            shopReopensOverride = nil
            shopNameOverride = nil
            shopLogoOverride = nil
            shopTypeOverride = nil
            shopRateOverride = nil
            shopRatingCountOverride = nil
            showClosedTopBanner = false
            selectedVariantId = ""
            await loadProductDetail()
            await refreshShopClosedMeta()
            if !effectiveShopAvailable {
                showClosedTopBanner = true
            }
        }
        .onChange(of: effectiveShopAvailable) { wasAvailable, available in
            if available {
                showClosedTopBanner = false
            } else if wasAvailable {
                showClosedTopBanner = true
            }
        }
        .alert("Un solo producto", isPresented: $showCarWashSingleProductAlert) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text(CartCarWashSingleProductPolicy.message)
        }
        .alert("Dirección requerida", isPresented: $showAddressRequiredForCartAlert) {
            Button("Cancelar", role: .cancel) {
                onCancelNeedsAddress()
            }
            Button("Agregar dirección") {
                onNeedsAddress()
            }
        } message: {
            Text("Agrega primero una dirección antes de comenzar a agregar productos al carrito.")
        }
        .alert("¿Cambiar de tienda?", isPresented: $showShopSwitchAlert) {
            Button("Cancelar", role: .cancel) {}
            Button("Continuar", role: .destructive) {
                onClearCart()
                switch onAddToCart(quantity, loadedDetail, comboVariantForCart ?? selectedVariant) {
                case .success:
                    quantity = 1
                case .blockedCarWash:
                    showCarWashSingleProductAlert = true
                case .needsAddress:
                    showAddressRequiredForCartAlert = true
                case .needsShopSwitch:
                    break
                }
            }
        } message: {
            Text("Si agregas este producto perderás los productos de tu carrito actual.")
        }
    }

    private var heroSection: some View {
        ZStack(alignment: .top) {
            TabView(selection: $imagePage) {
                if imageUrls.isEmpty {
                    heroImagePage(urlString: nil)
                        .tag(0)
                } else {
                    ForEach(Array(imageUrls.enumerated()), id: \.offset) { index, urlString in
                        heroImagePage(urlString: urlString)
                            .tag(index)
                    }
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            if imageUrls.count > 1 {
                HStack(spacing: 6) {
                    ForEach(imageUrls.indices, id: \.self) { index in
                        Circle()
                            .fill(index == imagePage ? Color.white : Color.white.opacity(0.55))
                            .frame(width: index == imagePage ? 8 : 6, height: index == imagePage ? 8 : 6)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 36)
            }

            HStack {
                overlayIconButton(systemName: "chevron.left", action: onBack)
                Spacer()
                Button(action: onCartClick) {
                    HomeCartIconBadge(count: cartItemCount)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .safeAreaPadding(.top)

            overlayIconButton(
                systemName: isFavorite ? "heart.fill" : "heart",
                tint: isFavorite ? DobbyBrandColor.primary : .primary,
                action: { favoritesStore.toggle(from: displayProduct) }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .padding(.trailing, 16)
            .padding(.bottom, cardOverlap + 12)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .ignoresSafeArea(edges: .top)
    }

    private func heroImagePage(urlString: String?) -> some View {
        Color.white
            .overlay {
                LoadingRemoteImage(
                    urlString: urlString,
                    contentMode: .fit,
                    placeholderBackground: .white
                ) {
                    ProductImagePlaceholder()
                }
                .padding(.horizontal, 16)
                .padding(.top, 20)
                .padding(.bottom, cardOverlap + 12)
                .safeAreaPadding(.top)
            }
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            if displayShopName != nil || displayShopLogoUrl != nil {
                shopHeaderRow
                    .padding(.bottom, 16)
            }

            Text(displayProduct.name)
                .font(.title2.weight(.bold))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let desc = displayDescription {
                Text(desc)
                    .font(.body)
                    .foregroundStyle(ProductDetailPalette.mutedText)
                    .padding(.top, 10)
            }

            if !displayGroups.isEmpty {
                if showVariants {
                    ProductVariantPicker(
                        variants: displayVariants,
                        selectedId: selectedVariantId,
                        hasPromotion: displayProduct.hasPromotion,
                        discount: displayProduct.discount,
                        onSelect: { selectedVariantId = $0.id }
                    )
                    .padding(.top, 14)
                }
                comboPicker
                    .padding(.top, 14)
                priceBlock
                    .padding(.top, 14)
            } else if showVariants {
                ProductVariantPicker(
                    variants: displayVariants,
                    selectedId: selectedVariantId,
                    hasPromotion: displayProduct.hasPromotion,
                    discount: displayProduct.discount,
                    onSelect: { selectedVariantId = $0.id }
                )
                .padding(.top, 14)
            } else {
                priceBlock
                    .padding(.top, 14)
            }

            Divider()
                .overlay(ProductDetailPalette.divider)
                .padding(.vertical, 12)

            statusRow
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var shopHeaderRow: some View {
        let content = HStack(alignment: .center, spacing: 12) {
            shopLogoView

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(displayShopName ?? "Tienda")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if canOpenShop {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ProductDetailPalette.mutedText)
                    }
                }
                Text(shopTypeSubtitle)
                    .font(.caption)
                    .foregroundStyle(ProductDetailPalette.mutedText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HomeRatingDisplay(rate: displayShopRate, ratingCount: displayShopRatingCount)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())

        return Group {
            if canOpenShop, let shopId = effectiveShopId, let name = displayShopName {
                Button {
                    onShopTap?(shopId, name, displayShopType)
                } label: {
                    content
                }
                .buttonStyle(.plain)
            } else {
                content
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(canOpenShop ? .isButton : [])
        .accessibilityLabel(displayShopName ?? "Tienda")
    }

    private var shopLogoView: some View {
        LoadingRemoteImage(
            urlString: displayShopLogoUrl,
            contentMode: .fill,
            placeholderBackground: ProductDetailPalette.ratingPillBg
        ) {
            Image(systemName: "storefront.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(ProductDetailPalette.mutedText)
        }
        .frame(width: 44, height: 44)
        .clipped()
        .clipShape(Circle())
        .overlay {
            Circle()
                .stroke(ProductDetailPalette.divider, lineWidth: 1)
        }
    }

    private var comboPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(displayGroups.enumerated()), id: \.element.id) { index, group in
                let expanded = expandedComboGroupId == group.id
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        ZStack(alignment: .bottomLeading) {
                            LoadingRemoteImage(
                                urlString: group.imageUrl,
                                contentMode: .fill,
                                placeholderBackground: Color(red: 0.96, green: 0.96, blue: 0.97)
                            ) {
                                Image(systemName: "fork.knife")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundStyle(Color(red: 0.11, green: 0.11, blue: 0.12))
                            }
                            .frame(width: 48, height: 48)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            Text("\(index + 1)")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 20, height: 20)
                                .background(Circle().fill(Color(red: 0.11, green: 0.11, blue: 0.12)))
                                .offset(x: -4, y: 4)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(group.name)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text(comboChooseLabel(min: group.minSelect, max: group.maxSelect))
                                .font(.caption)
                                .foregroundStyle(ProductDetailPalette.mutedText)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ProductDetailPalette.mutedText)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        expandedComboGroupId = expanded ? nil : group.id
                    }
                    if expanded {
                        ForEach(group.options) { option in
                            let selected = selectedOptionIds.contains(option.id)
                            Button {
                                toggleComboOption(group: group, optionId: option.id)
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        Circle()
                                            .stroke(Color(red: 0.11, green: 0.11, blue: 0.12), lineWidth: 1.5)
                                            .frame(width: 22, height: 22)
                                        if selected {
                                            Circle()
                                                .fill(Color(red: 0.11, green: 0.11, blue: 0.12))
                                                .frame(width: 22, height: 22)
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    Text(option.name)
                                        .font(.body.weight(selected ? .semibold : .regular))
                                        .foregroundStyle(.primary)
                                    Spacer(minLength: 8)
                                    if ComboCart.showsOptionPrice(group: group, option: option, selected: selectedOptionIds) {
                                        Text(String(format: "+$%.2f", option.price))
                                            .font(.subheadline)
                                            .foregroundStyle(ProductDetailPalette.mutedText)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 14)
                                .background(Color.white)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14)
                                        .stroke(selected ? Color(red: 0.11, green: 0.11, blue: 0.12) : ProductDetailPalette.divider, lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 12)
                        }
                        .padding(.bottom, 12)
                    }
                }
                .background(Color.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(ProductDetailPalette.divider, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .onAppear {
            if expandedComboGroupId == nil {
                expandedComboGroupId = displayGroups.first?.id
            }
        }
        .onChange(of: displayGroups.map(\.id)) { _, ids in
            if expandedComboGroupId == nil || !ids.contains(expandedComboGroupId ?? "") {
                expandedComboGroupId = ids.first
            }
        }
    }

    private func comboChooseLabel(min: Int, max: Int) -> String {
        if min == 0 {
            return max == 1 ? "Extra opcional" : "Elige hasta \(max)"
        }
        if min == max {
            return min == 1 ? "Elige 1 opción" : "Elige \(min) opciones"
        }
        return "Elige \(min) a \(max) opciones"
    }

    private func toggleComboOption(group: ProductOptionGroup, optionId: String) {
        let groupIds = Set(group.options.map(\.id))
        var current = selectedOptionIds.filter { groupIds.contains($0) }
        if let index = current.firstIndex(of: optionId) {
            current.remove(at: index)
        } else if group.maxSelect <= 1 {
            current = [optionId]
        } else if current.count < group.maxSelect {
            current.append(optionId)
        }
        let others = selectedOptionIds.filter { !groupIds.contains($0) }
        selectedOptionIds = others + current
    }

    private var priceBlock: some View {
        Group {
            if showPromotion {
                HStack(spacing: 8) {
                    Text(String(format: "$%.2f", discountedPrice))
                        .font(.title3.weight(.bold))
                    HStack(spacing: 4) {
                        Text("-\(validDiscount)%")
                            .font(.caption2.weight(.bold))
                        Text(String(format: "$%.2f", displayProduct.price))
                            .font(.caption2)
                            .strikethrough()
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(ProductDetailPalette.promoOrange)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            } else {
                Text(String(format: "$%.2f", listPrice))
                    .font(.title3.weight(.bold))
            }
        }
        .foregroundStyle(.primary)
    }

    private var statusRow: some View {
        let statusColor = effectiveShopAvailable ? DobbyBrandColor.primary : ProductDetailPalette.closedGray
        return HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "clock")
                    .font(.system(size: 14))
                Text(deliveryEtaLabel)
                    .font(.subheadline.weight(.medium))
            }
            .foregroundStyle(DobbyBrandColor.primary)
            .frame(maxWidth: .infinity)

            Rectangle()
                .fill(DobbyBrandColor.primary.opacity(0.25))
                .frame(width: 1, height: 18)

            HStack(spacing: 6) {
                Image(systemName: "takeoutbag.and.cup.and.straw.fill")
                    .font(.system(size: 14))
                Text(effectiveShopAvailable ? "Disponible" : "No disponible")
                    .font(.subheadline.weight(.medium))
            }
            .foregroundStyle(statusColor)
            .frame(maxWidth: .infinity)
        }
    }

    private var bottomActionBar: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) {
                HStack(spacing: 0) {
                    Button {
                        if quantity > 1 { quantity -= 1 }
                    } label: {
                        Image(systemName: "minus")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(DobbyBrandColor.primary)
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                    .disabled(quantity <= 1)

                    Text("\(quantity)")
                        .font(.title3.monospacedDigit().weight(.medium))
                        .frame(minWidth: 28)

                    Button {
                        let shopType = loadedDetail?.shopType
                        if CartCarWashSingleProductPolicy.isCarWash(shopType), quantity >= 1 {
                            showCarWashSingleProductAlert = true
                        } else {
                            quantity += 1
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(DobbyBrandColor.primary)
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(ProductDetailPalette.quantityPillBg)
                .clipShape(Capsule())

                Button {
                    switch onAddToCart(quantity, loadedDetail, comboVariantForCart ?? selectedVariant) {
                    case .success:
                        quantity = 1
                    case .blockedCarWash:
                        showCarWashSingleProductAlert = true
                    case .needsAddress:
                        showAddressRequiredForCartAlert = true
                    case .needsShopSwitch:
                        showShopSwitchAlert = true
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "cart.fill")
                            .font(.system(size: 16))
                        Text("Añadir al carrito")
                            .font(.subheadline.weight(.semibold))
                        Spacer(minLength: 8)
                        Rectangle()
                            .fill(Color.white.opacity(0.35))
                            .frame(width: 1, height: 16)
                        Text(String(format: "$%.2f", lineTotal))
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity)
                    .background(canAddToCart ? DobbyBrandColor.primary : DobbyBrandColor.primary.opacity(0.45))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!canAddToCart)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.white)
        }
    }

    private func overlayIconButton(
        systemName: String,
        tint: Color = .primary,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(Color.white)
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
    }

    private func loadProductDetail() async {
        loadedDetail = nil
        detailFetchFinished = false
        if product.isPromotionPushStub, let tokenRefresh {
            await tokenRefresh.refreshAccessTokenOnForeground()
        }
        for attempt in 0 ..< 6 {
            if Task.isCancelled { return }
            switch await placesRepository.getProduct(id: product.id) {
            case .success(let detail):
                loadedDetail = detail
                if selectedVariantId.isEmpty {
                    selectedVariantId = detail.variants.min(by: { $0.price < $1.price })?.id ?? ""
                }
                detailFetchFinished = true
                return
            case .failure:
                if attempt < 5 {
                    if let tokenRefresh {
                        await tokenRefresh.refreshAccessTokenOnForeground()
                    }
                    try? await Task.sleep(nanoseconds: UInt64(300_000_000 * UInt64(attempt + 1)))
                }
            }
        }
        detailFetchFinished = true
    }

    private func refreshShopClosedMeta() async {
        let shopId = CartShopSwitchPolicy.normalized(loadedDetail?.shopId)
            ?? CartShopSwitchPolicy.normalized(product.shopId)
        guard let shopId, !shopId.isEmpty else { return }
        switch await placesRepository.getShopProducts(shopId: shopId) {
        case .success(let page):
            shopAvailableOverride = page.isShopAvailableForOrders
            shopStatusOverride = page.shopStatus
            let name = page.shopName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !name.isEmpty { shopNameOverride = name }
            if let logo = page.logoUrl, !logo.isEmpty { shopLogoOverride = logo }
            if let type = CartShopSwitchPolicy.normalized(page.shopType) { shopTypeOverride = type }
            shopRateOverride = page.rate
            shopRatingCountOverride = page.ratingCount
            shopReopensOverride = HomeShopHours.formatShopReopensLabel(
                shopStatus: page.shopStatus,
                openingHour: page.openingHour,
                openingDays: page.openingDays,
                closingHour: page.closingHour,
                openingSchedules: page.openingSchedules
            )
        case .failure:
            break
        }
    }
}
