//
//  Supabase.swift
//  MoneyMemo
//
//  Created by HUAWEI MateBook X on 2025/12/19.
//


import Foundation
import Supabase

let supabase = SupabaseClient(
    supabaseURL: URL(string: Secrets.supabaseURL)!,
    supabaseKey: Secrets.supabaseKey
)
