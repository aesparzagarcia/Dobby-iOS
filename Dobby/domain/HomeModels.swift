//
//  HomeModels.swift
//  Dobby
//

import Foundation
import UIKit

/// Shared sizing for home “Best sellers” cards and shop product grid so tiles match.
enum HomeProductCardLayout {
    static func featuredCardWidth(screenWidth: CGFloat = UIScreen.main.bounds.width) -> CGFloat {
        HomeLayoutConstants.featuredCardWidth(screenWidth: screenWidth)
    }

    static func cardWidth(screenWidth: CGFloat = UIScreen.main.bounds.width) -> CGFloat {
        HomeLayoutConstants.productCardWidth(featuredWidth: featuredCardWidth(screenWidth: screenWidth))
    }

    static let shopGridHorizontalPadding: CGFloat = 18
}

struct ShopHourWindow: Hashable, Sendable {
    let days: [String]
    let open: String
    let close: String
}

struct FeaturedPlace: Identifiable, Hashable {
    let id: String
    let name: String
    let imageUrl: String?
    let typeLabel: String
    let isService: Bool
    let shopType: String?
    let serviceCategory: String?
    let rate: Float
    let openingHour: String?
    let closingHour: String?
    let openingDays: [String]
    let openingSchedules: [ShopHourWindow]
    let latitude: Double?
    let longitude: Double?
    /// Shop operational status: AVAILABLE / SLOW / HIGH_DEMAND. Nil for services.
    let shopStatus: String?
}

struct BestSellerProduct: Identifiable, Hashable {
    let id: String
    let name: String
    let imageUrl: String?
    let price: Double
    let rate: Float
    let hasPromotion: Bool
    let discount: Int
    let shopId: String?
}

struct ProductVariant: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let price: Double
}

struct ProductOption: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    var imageUrl: String? = nil
    var price: Double = 0
}

struct ProductOptionGroup: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let minSelect: Int
    let maxSelect: Int
    var imageUrl: String? = nil
    let options: [ProductOption]
}

/// Parity with Android `com.ares.ewe.domain.model.ShopProduct` (`app/shops/{id}/products`).
struct ShopProduct: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let description: String?
    let price: Double
    let imageUrl: String?
    let rate: Float
    let ratingCount: Int
    let hasPromotion: Bool
    let discount: Int
    let shopId: String?
    let category: String?
    var variants: [ProductVariant] = []
    var optionGroups: [ProductOptionGroup] = []

    var hasMultiplePresentations: Bool { variants.count > 1 }

    var hasComboChoices: Bool { !optionGroups.isEmpty }

    var displayListPrice: Double {
        hasMultiplePresentations ? (variants.map(\.price).min() ?? price) : price
    }

    func unitPrice(for base: Double) -> Double {
        let validDiscount = max(0, min(100, discount))
        if hasPromotion && validDiscount > 0 {
            return base * (1 - Double(validDiscount) / 100)
        }
        return base
    }
}

struct ShopProductsPage: Sendable {
    let shopStatus: String
    let openingHour: String?
    let closingHour: String?
    let openingDays: [String]
    let openingSchedules: [ShopHourWindow]
    let products: [ShopProduct]
    let shopName: String?
    let shopType: String?
    let logoUrl: String?
    let rate: Float
    let ratingCount: Int
    let jobsDone: Int

    var isShopAvailableForOrders: Bool {
        HomeShopHours.isShopAvailableForOrders(
            shopStatus: shopStatus,
            openingHour: openingHour,
            closingHour: closingHour,
            openingDays: openingDays,
            openingSchedules: openingSchedules
        )
    }
}

/// Parity with Android `com.ares.ewe.domain.model.FavoriteProduct`.
struct FavoriteProduct: Identifiable, Hashable, Sendable {
    let productId: String
    let name: String
    let price: Double
    let imageUrl: String?
    let rate: Float
    let hasPromotion: Bool
    let discount: Int

    var id: String { productId }

    func toBestSellerProduct() -> BestSellerProduct {
        BestSellerProduct(
            id: productId,
            name: name,
            imageUrl: imageUrl,
            price: price,
            rate: rate,
            hasPromotion: hasPromotion,
            discount: discount,
            shopId: nil
        )
    }
}

/// From `GET app/products/:id` (parity with Android `ProductDetail`).
struct ProductDetail: Sendable {
    let id: String
    let name: String
    let description: String?
    let price: Double
    let imageUrls: [String]
    let rate: Float
    let ratingCount: Int
    let hasPromotion: Bool
    let discount: Int
    let shopId: String?
    let shopType: String?
    let shopName: String?
    let shopLogoUrl: String?
    let shopRate: Float
    let shopRatingCount: Int
    var variants: [ProductVariant] = []
    var optionGroups: [ProductOptionGroup] = []

    var hasMultiplePresentations: Bool { variants.count > 1 }

    var hasComboChoices: Bool { !optionGroups.isEmpty }
}

/// Parity with Android `ServiceDetail` (`GET app/services/:id`).
struct ServiceDetail: Sendable, Equatable {
    let id: String
    let name: String
    let description: String?
    let imageUrl: String?
    let category: String?
    let rate: Float
    let address: String?
    let lat: Double?
    let lng: Double?
}

/// Parity with Android `CartLineKinds`.
enum CartLineKinds {
    static let product = "PRODUCT"
    static let service = "SERVICE"

    static func serviceLineId(serviceId: String, serviceNumber: String) -> String {
        let number = serviceNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        return "svc:\(serviceId):\(number)"
    }
}

/// Payload for `NavigationStack` product detail (home best sellers + shop grid).
struct ProductDetailRoute: Hashable, Sendable {
    let id: String
    let name: String
    let description: String?
    let imageUrl: String?
    let price: Double
    let rate: Float
    let hasPromotion: Bool
    let discount: Int
    let pickupLatitude: Double?
    let pickupLongitude: Double?
    let shopId: String?
    let shopName: String?
    let shopLogoUrl: String?
    let shopType: String?
    let shopRate: Float
    let shopRatingCount: Int
    let ratingCount: Int
    let isShopAvailableForOrders: Bool
    let shopStatus: String?
    let shopReopensLabel: String?

    private static func closedMeta(from place: FeaturedPlace?) -> (status: String?, reopens: String?) {
        guard let place, !place.isService else { return (nil, nil) }
        return (
            place.shopStatus,
            HomeShopHours.formatShopReopensLabel(
                shopStatus: place.shopStatus,
                openingHour: place.openingHour,
                openingDays: place.openingDays,
                closingHour: place.closingHour,
                openingSchedules: place.openingSchedules
            )
        )
    }

    init(bestSeller: BestSellerProduct, featuredPlaces: [FeaturedPlace] = []) {
        id = bestSeller.id
        name = bestSeller.name
        description = nil
        imageUrl = bestSeller.imageUrl
        price = bestSeller.price
        rate = bestSeller.rate
        hasPromotion = bestSeller.hasPromotion
        discount = bestSeller.discount
        pickupLatitude = nil
        pickupLongitude = nil
        shopId = CartShopSwitchPolicy.normalized(bestSeller.shopId)
        let place = featuredPlaces.first {
            $0.id == CartShopSwitchPolicy.normalized(bestSeller.shopId) && !$0.isService
        }
        shopName = place?.name
        shopLogoUrl = place?.imageUrl
        shopType = place?.shopType
        shopRate = place?.rate ?? 0
        shopRatingCount = 0
        ratingCount = 0
        isShopAvailableForOrders = HomeShopHours.isProductShopAvailableForOrders(
            shopId: bestSeller.shopId,
            featuredPlaces: featuredPlaces
        )
        let meta = Self.closedMeta(from: place)
        shopStatus = meta.status
        shopReopensLabel = meta.reopens
    }

    init(
        shopProduct: ShopProduct,
        pickupLatitude: Double? = nil,
        pickupLongitude: Double? = nil,
        isShopAvailableForOrders: Bool = true,
        shopIdFallback: String? = nil,
        shopStatus: String? = nil,
        shopReopensLabel: String? = nil,
        shopName: String? = nil,
        shopLogoUrl: String? = nil,
        shopType: String? = nil,
        shopRate: Float = 0,
        shopRatingCount: Int = 0
    ) {
        id = shopProduct.id
        name = shopProduct.name
        description = shopProduct.description
        imageUrl = shopProduct.imageUrl
        price = shopProduct.price
        rate = shopProduct.rate
        hasPromotion = shopProduct.hasPromotion
        discount = shopProduct.discount
        self.pickupLatitude = pickupLatitude
        self.pickupLongitude = pickupLongitude
        shopId = CartShopSwitchPolicy.normalized(shopProduct.shopId)
            ?? CartShopSwitchPolicy.normalized(shopIdFallback)
        self.shopName = shopName
        self.shopLogoUrl = shopLogoUrl
        self.shopType = CartShopSwitchPolicy.normalized(shopType)
        self.shopRate = shopRate
        self.shopRatingCount = shopRatingCount
        ratingCount = shopProduct.ratingCount
        self.isShopAvailableForOrders = isShopAvailableForOrders
        self.shopStatus = shopStatus
        self.shopReopensLabel = shopReopensLabel
    }

    init(
        detail: ProductDetail,
        pickupLatitude: Double? = nil,
        pickupLongitude: Double? = nil,
        shopId: String? = nil,
        isShopAvailableForOrders: Bool = true,
        shopStatus: String? = nil,
        shopReopensLabel: String? = nil
    ) {
        id = detail.id
        name = detail.name
        description = detail.description
        imageUrl = detail.imageUrls.first
        price = detail.price
        rate = detail.rate
        hasPromotion = detail.hasPromotion
        discount = detail.discount
        self.pickupLatitude = pickupLatitude
        self.pickupLongitude = pickupLongitude
        self.shopId = CartShopSwitchPolicy.normalized(shopId)
            ?? CartShopSwitchPolicy.normalized(detail.shopId)
        shopName = detail.shopName
        shopLogoUrl = detail.shopLogoUrl
        shopType = CartShopSwitchPolicy.normalized(detail.shopType)
        shopRate = detail.shopRate
        shopRatingCount = detail.shopRatingCount
        ratingCount = detail.ratingCount
        self.isShopAvailableForOrders = isShopAvailableForOrders
        self.shopStatus = shopStatus
        self.shopReopensLabel = shopReopensLabel
    }

    /// Deep link from promotion push; list fields may come from FCM `data` until `GET app/products/:id` completes.
    init(
        promotionPush productId: String,
        shopId: String?,
        productName: String? = nil,
        discountPercent: Int? = nil,
        isShopAvailableForOrders: Bool = true,
        featuredPlaces: [FeaturedPlace] = []
    ) {
        id = productId
        let trimmedName = productName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        name = trimmedName.isEmpty ? "Promoción" : trimmedName
        description = nil
        imageUrl = nil
        price = 0
        rate = 0
        let pct = max(0, min(100, discountPercent ?? 0))
        hasPromotion = pct > 0
        discount = pct
        pickupLatitude = nil
        pickupLongitude = nil
        self.shopId = CartShopSwitchPolicy.normalized(shopId)
        let place = featuredPlaces.first {
            $0.id == CartShopSwitchPolicy.normalized(shopId) && !$0.isService
        }
        shopName = place?.name
        shopLogoUrl = place?.imageUrl
        shopType = place?.shopType
        shopRate = place?.rate ?? 0
        shopRatingCount = 0
        ratingCount = 0
        self.isShopAvailableForOrders = isShopAvailableForOrders
        let meta = Self.closedMeta(from: place)
        shopStatus = meta.status
        shopReopensLabel = meta.reopens
    }

    /// Route from push before API returns full product (price still loads from server).
    var isPromotionPushStub: Bool {
        price == 0 && imageUrl == nil
    }

    init(favorite: FavoriteProduct) {
        id = favorite.productId
        name = favorite.name
        description = nil
        imageUrl = favorite.imageUrl
        price = favorite.price
        rate = favorite.rate
        hasPromotion = favorite.hasPromotion
        discount = favorite.discount
        pickupLatitude = nil
        pickupLongitude = nil
        shopId = nil
        shopName = nil
        shopLogoUrl = nil
        shopType = nil
        shopRate = 0
        shopRatingCount = 0
        ratingCount = 0
        isShopAvailableForOrders = true
        shopStatus = nil
        shopReopensLabel = nil
    }

    /// Single-unit price after promotion discount (matches product detail screen).
    var unitPriceAfterDiscount: Double {
        let vd = max(0, min(100, discount))
        if hasPromotion && vd > 0 {
            return price * (1 - Double(vd) / 100)
        }
        return price
    }
}

/// One row in the local shopping cart (until a cart API exists).
struct CartLineItem: Identifiable, Hashable, Sendable {
    let productId: String
    var variantId: String = ""
    var variantName: String? = nil
    var name: String
    var imageUrl: String?
    var quantity: Int
    /// Unit price after promotion (what the customer pays per unit).
    var unitPrice: Double
    /// List / original unit price from the API (`price` before discount).
    var listUnitPrice: Double
    var hasPromotion: Bool
    var discount: Int
    /// Tienda de recogida si se añadió desde detalle con coordenadas (ETA en carrito).
    var pickupLatitude: Double?
    var pickupLongitude: Double?
    var shopId: String?
    /// `PRODUCT` (tienda) o `SERVICE` (pago de servicio).
    var lineKind: String = CartLineKinds.product
    var serviceId: String? = nil
    var serviceNumber: String? = nil

    var id: String { "\(productId)|\(variantId)" }

    var isServicePayment: Bool {
        lineKind.caseInsensitiveCompare(CartLineKinds.service) == .orderedSame
    }

    var lineTotal: Double {
        Double(quantity) * unitPrice
    }

    /// What the line would cost at list price (for strikethrough when `hasPromotion`).
    var lineTotalAtListPrice: Double {
        Double(quantity) * listUnitPrice
    }
}

struct HomeData: Sendable {
    let featuredPlaces: [FeaturedPlace]
    let bestSellerProducts: [BestSellerProduct]
}

struct Ad: Identifiable, Hashable {
    let id: String
    let imageUrl: String?
    let name: String
    let description: String?
    let address: String?
    let contactPhone: String?
    let whatsapp: String?
    let email: String?
    let facebookUrl: String?
    let instagramUrl: String?
    /// 0 = normal … 3 = premium (más apariciones en carrusel).
    let priority: Int
}

/// Slide único en carrusel (anuncios de alta prioridad se repiten más).
struct AdCarouselSlide: Identifiable, Hashable {
    let id: String
    let ad: Ad

    static func weighted(from ads: [Ad]) -> [AdCarouselSlide] {
        // Un solo anuncio: un slide, sin rotar.
        if ads.count <= 1 {
            return ads.map { AdCarouselSlide(id: $0.id, ad: $0) }
        }
        let sorted = ads.sorted { lhs, rhs in
            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            return lhs.id > rhs.id
        }
        return sorted.flatMap { ad -> [AdCarouselSlide] in
            let weight = min(max(ad.priority, 0), 3) + 1
            return (0 ..< weight).map { index in
                AdCarouselSlide(id: "\(ad.id)-\(index)", ad: ad)
            }
        }
    }
}
