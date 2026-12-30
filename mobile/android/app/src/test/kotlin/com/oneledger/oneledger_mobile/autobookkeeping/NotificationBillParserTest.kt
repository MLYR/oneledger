package com.oneledger.oneledger_mobile.autobookkeeping

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** 通知栏与银行动账短信解析单元测试。 */
class NotificationBillParserTest {

    @Test
    fun parsesWechatPaymentAndRejectsNormalChat() {
        val pay = NotificationBillParser.parse(
            packageName = "com.tencent.mm",
            titleRaw = "微信支付",
            bodyRaw = "已支付 ¥38.50，向星巴克咖啡付款，使用零钱扣款",
            timestampMs = 1_760_000_000_000L,
        )
        assertTrue(pay is ParseOutcome.Matched)
        val cand = (pay as ParseOutcome.Matched).candidate
        assertEquals("wechat", cand.sourceApp)
        assertEquals("38.50", cand.amount)
        assertEquals("expense", cand.txType)
        assertEquals("星巴克咖啡", cand.merchant)
        assertEquals("微信零钱", cand.paymentMethod)

        val chat = NotificationBillParser.parse(
            packageName = "com.tencent.mm",
            titleRaw = "张三",
            bodyRaw = "中午吃饭付款 50.00 元，你记得转我",
        )
        assertTrue(chat is ParseOutcome.Skipped)
        assertEquals("wechat_non_payment", (chat as ParseOutcome.Skipped).reason)
    }

    @Test
    fun parsesBankSmsAndExtractsTailNumberPaymentMethod() {
        val sms = NotificationBillParser.parse(
            packageName = "com.android.mms",
            titleRaw = "95555",
            bodyRaw = "【招商银行】您尾号1234的信用卡12月28日消费人民币268.00元，商户：山姆会员商店。",
        )
        assertTrue(sms is ParseOutcome.Matched)
        val cand = (sms as ParseOutcome.Matched).candidate
        assertEquals("bank", cand.sourceApp)
        assertEquals("268.00", cand.amount)
        assertEquals("expense", cand.txType)
        assertEquals("招商银行信用卡(1234)", cand.paymentMethod)
        assertEquals("山姆会员商店", cand.merchant)
    }

    @Test
    fun parsesAlipayIncomeAndDropsOtpSms() {
        val alipay = NotificationBillParser.parse(
            packageName = "com.eg.android.AlipayGphone",
            titleRaw = "支付宝",
            bodyRaw = "收款到账 ¥200.00",
        )
        assertTrue(alipay is ParseOutcome.Matched)
        assertEquals("income", (alipay as ParseOutcome.Matched).candidate.txType)
        assertEquals("200.00", alipay.candidate.amount)

        val otp = NotificationBillParser.parse(
            packageName = "com.android.mms",
            titleRaw = "招商银行",
            bodyRaw = "您的短信验证码为123456，支付金额¥500.00，请勿泄露。",
        )
        assertTrue(otp is ParseOutcome.Skipped)
        assertEquals("sensitive_notification", (otp as ParseOutcome.Skipped).reason)
    }
}
