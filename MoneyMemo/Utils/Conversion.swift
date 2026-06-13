//
//  Conversion.swift
//  MoneyMemo
//
//  Created by HUAWEI MateBook X on 2025/12/19.
//

import Foundation
import UIKit

// MARK: - 金额输入清洗
func sanitizeAmount(_ input: String) -> String {
    let filtered = input.filter { "0123456789.".contains($0) }
    let parts = filtered.split(separator: ".", omittingEmptySubsequences: false)

    if parts.count == 1 {
        let integerPart = parts[0].drop { $0 == "0" }
        return integerPart.isEmpty ? "0" : String(integerPart.prefix(9))
    }

    let integerPart = parts[0].drop { $0 == "0" }
    let decimalPart = parts[1].prefix(2)
    return "\(integerPart.isEmpty ? "0" : integerPart).\(decimalPart)"
}

// MARK: - 货币符号
func currencySymbol(_ newCurrency: String) -> String {
    switch newCurrency {
    case "CNY": return "¥"
    case "USD": return "$"
    case "HKD": return "HK$"
    default: return newCurrency
    }
}

// MARK: - UIImage → Base64
extension UIImage {
    func toBase64(maxSide: CGFloat = 1024, compressionQuality: CGFloat = 0.7) -> String? {
        let size = self.size
        let scale = min(maxSide / size.width, maxSide / size.height, 1)
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)

        UIGraphicsBeginImageContextWithOptions(newSize, true, 1.0)
        self.draw(in: CGRect(origin: .zero, size: newSize))
        let resizedImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()

        guard let finalImage = resizedImage,
              let data = finalImage.jpegData(compressionQuality: compressionQuality)
        else { return nil }

        return data.base64EncodedString()
    }
}

// MARK: - Date 扩展
extension Date {
    func startOfDay() -> Date {
        Calendar.current.startOfDay(for: self)
    }

    func endOfDay() -> Date {
        Calendar.current.date(
            bySettingHour: 23,
            minute: 59,
            second: 59,
            of: self
        ) ?? self
    }
}
