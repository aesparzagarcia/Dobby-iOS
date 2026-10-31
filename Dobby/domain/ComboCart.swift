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

    static func encode(_ choices: [ComboChoice]) -> String {
        let payload = choices.map { ["groupName": $0.groupName, "optionName": $0.optionName] }
        guard JSONSerialization.isValidJSONObject(payload),
              let data = try? JSONSerialization.data(withJSONObject: payload),
              let text = String(data: data, encoding: .utf8) else {
            return prefix + "[]"
        }
        return prefix + text
    }

    static func decode(_ variantId: String) -> [ComboChoice] {
        guard isComboLine(variantId) else { return [] }
        let raw = String(variantId.dropFirst(prefix.count))
        guard let data = raw.data(using: .utf8),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: String]] else {
            return []
        }
        return rows.compactMap { row in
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

    static func choices(groups: [ProductOptionGroup], selected: Set<String>) -> [ComboChoice] {
        groups.flatMap { group in
            group.options
                .filter { selected.contains($0.id) }
                .map { ComboChoice(groupName: group.name, optionName: $0.name) }
        }
    }

    static func isComplete(groups: [ProductOptionGroup], selected: Set<String>) -> Bool {
        if groups.isEmpty { return true }
        return groups.allSatisfy { group in
            let count = group.options.filter { selected.contains($0.id) }.count
            return count >= group.minSelect && count <= group.maxSelect
        }
    }
}
