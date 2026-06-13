//
//  TransactionType.swift
//  MoneyMemo
//
//  Created by HUAWEI MateBook X on 2026/6/13.
//

import Foundation

/// 交易类型，与数据库存储值一致
enum TransactionType: Int, Codable, CaseIterable {
    case expense = 0  // 支出
    case income  = 1  // 收入

    var displayName: String {
        switch self {
        case .expense: return "支出"
        case .income:  return "收入"
        }
    }
}
