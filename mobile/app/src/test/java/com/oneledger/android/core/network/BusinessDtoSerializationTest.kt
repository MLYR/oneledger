package com.oneledger.android.core.network

import com.oneledger.android.core.network.dto.AccountsSummaryDto
import com.oneledger.android.core.network.dto.DashboardTodayDto
import com.oneledger.android.core.network.dto.ExchangeFuturesOverviewDto
import com.oneledger.android.core.network.dto.PositionsResponseDto
import com.oneledger.android.core.network.dto.TransactionPageDto
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class BusinessDtoSerializationTest {

    private val json = Json {
        ignoreUnknownKeys = true
        explicitNulls = false
    }

    @Test
    fun parsesDashboardTodayAndPreservesDecimalStrings() {
        val raw = """
            {
              "base_currency": "CNY",
              "as_of": "2026-12-23T16:00:00+08:00",
              "net_worth": "123456.78",
              "total_assets": "128456.78",
              "cash_total": "28456.78",
              "invest_total": "100000.00",
              "liability_total": "5000.00",
              "today_pnl": "-212.29",
              "today_expense": "48.50",
              "today_income": "0.00",
              "has_estimated": true,
              "unknown_future_field": "ignored"
            }
        """.trimIndent()
        val dto = json.decodeFromString<DashboardTodayDto>(raw)
        assertEquals("123456.78", dto.netWorth.toPlainString())
        assertEquals("-212.29", dto.todayPnl.toPlainString())
        assertTrue(dto.hasEstimated)
    }

    @Test
    fun parsesPositionsAccountsFuturesAndTransactions() {
        val positionsRaw = """
            {
              "summary": {
                "base_currency": "CNY",
                "total_market_value": "88000.12345678",
                "total_cost_basis": "80000.00",
                "total_unrealized_pnl": "8000.12345678",
                "total_today_pnl": "120.55"
              },
              "items": [],
              "fetched_at": "2026-12-23T16:00:00+08:00"
            }
        """.trimIndent()
        val positions = json.decodeFromString<PositionsResponseDto>(positionsRaw)
        assertEquals("88000.12345678", positions.summary.totalMarketValue.toPlainString())

        val accountsRaw = """
            {
              "base_currency": "CNY",
              "total_cash_base": "20000.00",
              "total_invest_base": "88000.00",
              "total_liability_base": "5000.00",
              "net_worth_base": "103000.00",
              "total_today_pnl_base": "120.55",
              "items": []
            }
        """.trimIndent()
        val accounts = json.decodeFromString<AccountsSummaryDto>(accountsRaw)
        assertEquals("103000.00", accounts.netWorthBase.toPlainString())

        val futuresRaw = """
            {
              "base_currency": "CNY",
              "usd_to_base_fx": "7.23456789",
              "total_actual_equity_base": "4868.59",
              "total_open_positions": 4
            }
        """.trimIndent()
        val futures = json.decodeFromString<ExchangeFuturesOverviewDto>(futuresRaw)
        assertEquals("7.23456789", futures.usdToBaseFx.toPlainString())
        assertEquals(4, futures.totalOpenPositions)

        val txRaw = """
            {
              "items": [],
              "total": 0,
              "page": 1,
              "page_size": 30,
              "filtered_expense_base": "320.00",
              "filtered_income_base": "1500.00",
              "filtered_net_base": "1180.00"
            }
        """.trimIndent()
        val page = json.decodeFromString<TransactionPageDto>(txRaw)
        assertEquals("1180.00", page.filteredNetBase.toPlainString())
    }
}
