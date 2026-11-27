//
//  HomeDTOs.swift
//  Dobby
//

import Foundation

struct HomeResponseDTO: Decodable {
    let featuredPlaces: [FeaturedPlaceDTO]
    let bestSellerProducts: [BestSellerProductDTO]
}

struct ShopHourWindowDTO: Decodable {
    let days: [String]?
    let open: String?
    let close: String?
}

struct FeaturedPlaceDTO: Decodable {
    let id: String
    let name: String
    let logoUrl: String?
    let type: String?
    let category: String?
    let kind: String
    let rate: Float
    let lat: Double?
    let lng: Double?
    let openingHour: String?
    let closingHour: String?
    let openingDays: [String]?
    let openingSchedules: [ShopHourWindowDTO]?
    let status: String?

    enum CodingKeys: String, CodingKey {
        case id, name, logoUrl, type, category, kind, rate, lat, lng, status
        case openingHour = "opening_hour"
        case closingHour = "closing_hour"
        case openingDays = "opening_days"
        case openingSchedules = "opening_schedules"
    }
}

struct ProductOptionDTO: Decodable, Sendable {
    let id: String?
    let name: String
    let price: Double?
    let imageUrl: String?
}

struct ProductOptionGroupDTO: Decodable, Sendable {
    let id: String?
    let name: String
    let minSelect: Int
    let maxSelect: Int
    let imageUrl: String?
    let options: [ProductOptionDTO]
}

struct ProductVariantDTO: Decodable, Sendable {
    let id: String?
    let name: String
    let price: Double
}

struct ShopProductDTO: Decodable {
    let id: String
    let shopId: String?
    let name: String
    let description: String?
    let price: Double
    let imageUrl: String?
    let rate: Float
    let ratingCount: Int?
    let hasPromotion: Bool
    let discount: Int
    let category: String?
    let variants: [ProductVariantDTO]?
    let optionGroups: [ProductOptionGroupDTO]?

    enum CodingKeys: String, CodingKey {
        case id, name, description, price, imageUrl, rate, discount, category, variants, optionGroups
        case shopId = "shop_id"
        case ratingCount = "rating_count"
        case hasPromotion = "has_promotion"
    }
}

struct ShopInfoDTO: Decodable {
    let id: String?
    let name: String?
    let type: String?
    let logoUrl: String?
    let rate: Float?
    let ratingCount: Int?
    let jobsDone: Int?
    let status: String
    let openingHour: String?
    let closingHour: String?
    let openingDays: [String]?
    let openingSchedules: [ShopHourWindowDTO]?

    enum CodingKeys: String, CodingKey {
        case id, name, type, status, rate
        case logoUrl = "logo_url"
        case ratingCount = "rating_count"
        case jobsDone = "jobs_done"
        case openingHour = "opening_hour"
        case closingHour = "closing_hour"
        case openingDays = "opening_days"
        case openingSchedules = "opening_schedules"
    }
}

struct ShopProductsResponseDTO: Decodable {
    let shop: ShopInfoDTO
    let products: [ShopProductDTO]
}

struct BestSellerProductDTO: Decodable {
    let id: String
    let shopId: String?
    let name: String
    let imageUrl: String?
    let price: Double
    let rate: Float
    let hasPromotion: Bool
    let discount: Int

    enum CodingKeys: String, CodingKey {
        case id, name, imageUrl, price, rate, discount
        case shopId = "shop_id"
        case hasPromotion = "has_promotion"
    }
}

struct ProductDetailDTO: Decodable {
    let id: String
    let shopId: String?
    let shopType: String?
    let shopName: String?
    let shopLogoUrl: String?
    let shopRate: Float?
    let shopRatingCount: Int?
    let name: String
    let description: String?
    let price: Double
    let imageUrls: [String]?
    let rate: Float
    let ratingCount: Int?
    let hasPromotion: Bool
    let discount: Int
    let variants: [ProductVariantDTO]?
    let optionGroups: [ProductOptionGroupDTO]?

    enum CodingKeys: String, CodingKey {
        case id, name, description, price, imageUrls, rate, discount, variants, optionGroups
        case shopId = "shop_id"
        case shopType = "shop_type"
        case shopName = "shop_name"
        case shopLogoUrl = "shop_logo_url"
        case shopRate = "shop_rate"
        case shopRatingCount = "shop_rating_count"
        case ratingCount = "rating_count"
        case hasPromotion = "has_promotion"
    }
}

struct ServiceDetailDTO: Decodable {
    let id: String
    let name: String
    let description: String?
    let logoUrl: String?
    let category: String?
    let rate: Float
    let address: String?
    let lat: Double?
    let lng: Double?
}

/// `GET app/places` — solo usamos tiendas con coordenadas para ETA en carrito.
struct PlacesResponseDTO: Decodable {
    let shops: [AppPlaceShopDTO]
}

struct AppPlaceShopDTO: Decodable {
    let id: String
    let lat: Double?
    let lng: Double?
    /// RESTAURANT | SHOP | CAR_WASH | …
    let type: String?
}

struct AdDTO: Decodable {
    let id: String
    let imageUrl: String?
    let advertiserName: String
    let description: String?
    let address: String?
    let contactPhone: String?
    let whatsapp: String?
    let email: String?
    let facebookUrl: String?
    let instagramUrl: String?
    let priority: Int?
}

struct CreateAddressRequest: Encodable {
    let label: String
    let description: String?
    let address: String
    let lat: Double
    let lng: Double
    let isDefault: Bool

    enum CodingKeys: String, CodingKey {
        case label, description, address, lat, lng
        case isDefault = "is_default"
    }
}

struct AddressDTO: Decodable {
    let id: String
    let label: String
    let description: String?
    let address: String
    let lat: Double
    let lng: Double
    let isDefault: Bool
    let isActive: Bool

    enum CodingKeys: String, CodingKey {
        case id, label, description, address, lat, lng
        case isDefault = "is_default"
        case isActive = "is_active"
    }
}
