import Foundation

struct ComboChoice: Hashable, Sendable {
    let groupName: String
    let optionName: String
}

enum ComboCart {
    static let prefix = "combo:"

    static func isComboLine(_ variantId: String) -> Bool {
        variantId.hasPrefix(prefix)
    }

    struct DecodedLine {
        var servingId: String?
        var choices: [ComboChoice]
    }

    static func encode(_ choices: [ComboChoice], servingId: String? = nil) -> String {
        let rows = choices.map { ["groupName": $0.groupName, "optionName": $0.optionName] }
        let serving = servingId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let payload: Any = serving.isEmpty ? rows : ["variantId": serving, "choices": rows]
        guard JSONSerialization.isValidJSONObject(payload),
              let data = try? JSONSerialization.data(withJSONObject: payload),
              let text = String(data: data, encoding: .utf8) else {
            return prefix + "[]"
        }
        return prefix + text
    }

    static func decodeLine(_ variantId: String) -> DecodedLine {
        guard isComboLine(variantId) else { return DecodedLine(servingId: nil, choices: []) }
        let raw = String(variantId.dropFirst(prefix.count))
        guard let data = raw.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) else {
            return DecodedLine(servingId: nil, choices: [])
        }
        if let object = json as? [String: Any] {
            let serving = (object["variantId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let rows = object["choices"] as? [[String: String]] ?? []
            return DecodedLine(
                servingId: (serving?.isEmpty == false) ? serving : nil,
                choices: choices(from: rows)
            )
        }
        if let rows = json as? [[String: String]] {
            return DecodedLine(servingId: nil, choices: choices(from: rows))
        }
        return DecodedLine(servingId: nil, choices: [])
    }

    static func decode(_ variantId: String) -> [ComboChoice] {
        decodeLine(variantId).choices
    }

    private static func choices(from rows: [[String: String]]) -> [ComboChoice] {
        rows.compactMap { row in
            guard let group = row["groupName"], let option = row["optionName"],
                  !group.isEmpty, !option.isEmpty else { return nil }
            return ComboChoice(groupName: group, optionName: option)
        }
    }

    static func summary(_ choices: [ComboChoice]) -> String {
        var grouped: [(String, [String])] = []
        for choice in choices {
            if let index = grouped.firstIndex(where: { $0.0 == choice.groupName }) {
                grouped[index].1.append(choice.optionName)
            } else {
                grouped.append((choice.groupName, [choice.optionName]))
            }
        }
        return grouped.map { "\($0.0): \($0.1.joined(separator: ", "))" }.joined(separator: " · ")
    }

    static func choices(groups: [ProductOptionGroup], selected: [String]) -> [ComboChoice] {
        selected.compactMap { id in
            for group in groups {
                if let option = group.options.first(where: { $0.id == id }) {
                    return ComboChoice(groupName: group.name, optionName: option.name)
                }
            }
            return nil
        }
    }

    static func isComplete(groups: [ProductOptionGroup], selected: [String]) -> Bool {
        if groups.isEmpty { return true }
        return groups.allSatisfy { group in
            let count = group.options.filter { selected.contains($0.id) }.count
            return count >= group.minSelect && count <= group.maxSelect
        }
    }

    /// Las primeras `minSelect` van incluidas cuando se puede elegir más. Lo demás suma su extra.
    static func chargedExtra(groups: [ProductOptionGroup], selected: [String]) -> Double {
        groups.reduce(0) { partial, group in
            let picked = selectedInGroup(group, selected: selected)
            return partial + picked.dropFirst(includedCount(group)).reduce(0) { $0 + $1.price }
        }
    }

    static func showsOptionPrice(group: ProductOptionGroup, option: ProductOption, selected: [String]) -> Bool {
        guard option.price > 0 else { return false }
        if group.maxSelect <= group.minSelect { return true }
        let selectedIds = selectedInGroup(group, selected: selected).map(\.id)
        if selectedIds.count < group.minSelect { return false }
        guard let index = selectedIds.firstIndex(of: option.id) else { return true }
        return index >= group.minSelect
    }

    private static func includedCount(_ group: ProductOptionGroup) -> Int {
        group.maxSelect > group.minSelect ? group.minSelect : 0
    }

    private static func selectedInGroup(_ group: ProductOptionGroup, selected: [String]) -> [ProductOption] {
        selected.compactMap { id in group.options.first(where: { $0.id == id }) }
    }
}
