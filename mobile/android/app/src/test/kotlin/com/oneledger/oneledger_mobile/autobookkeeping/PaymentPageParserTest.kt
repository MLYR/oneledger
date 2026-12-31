package com.oneledger.oneledger_mobile.autobookkeeping

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** 几何账单模板解析器单元测试（覆盖微信/支付宝/电商/退款/待付款/敏感屏边界）。 */
class PaymentPageParserTest {

    @Test
    fun parsesWechatPaymentResultWithSplitCurrencyAndCouponDecoy() {
        val nodes = listOf(
            PageTextNode("支付成功", 360, 120, 720, 180),
            PageTextNode("星巴克咖啡", 340, 260, 740, 320),
            // 故意将货币符号与数字拆成两个节点并加大主金额字框高度。
            PageTextNode("¥", 300, 370, 350, 440),
            PageTextNode("38.50", 358, 350, 720, 460),
            PageTextNode("已优惠 ¥5.00", 360, 500, 700, 540),
            PageTextNode("付款方式", 80, 620, 280, 665),
            PageTextNode("招商银行信用卡(1234)", 520, 620, 1000, 665),
            // 模拟页脚免密支付文案，不应被误杀。
            PageTextNode("已开启小额免密支付", 280, 900, 800, 945),
        )
        val outcome = PaymentPageParser.parse(
            nodes = nodes,
            channel = "accessibility",
            packageName = "com.tencent.mm",
            nowMs = 1_760_000_000_000L,
        )
        assertTrue(outcome is ParseOutcome.Matched)
        val cand = (outcome as ParseOutcome.Matched).candidate
        assertEquals("wechat", cand.sourceApp)
        assertEquals("expense", cand.txType)
        assertEquals("38.50", cand.amount)
        assertEquals("星巴克咖啡", cand.merchant)
        assertEquals("招商银行信用卡(1234)", cand.paymentMethod)
        assertFalse(cand.isBillDetailPage)
    }

    @Test
    fun parsesWechatBillDetailAndHonorsToggle() {
        val nodes = listOf(
            PageTextNode("账单详情", 400, 100, 680, 160),
            PageTextNode("瑞幸咖啡", 360, 220, 720, 280),
            PageTextNode("-18.90", 360, 320, 720, 430),
            PageTextNode("支付时间", 80, 540, 280, 585),
            PageTextNode("2026-12-28 09:15:30", 520, 540, 980, 585),
            PageTextNode("支付方式", 80, 620, 280, 665),
            PageTextNode("零钱", 860, 620, 980, 665),
        )
        val disabled = PaymentPageParser.parse(nodes, "accessibility", "com.tencent.mm", recognizeBillDetail = false)
        assertTrue(disabled is ParseOutcome.Skipped)
        assertEquals("bill_detail_disabled", (disabled as ParseOutcome.Skipped).reason)

        val enabled = PaymentPageParser.parse(nodes, "accessibility", "com.tencent.mm", recognizeBillDetail = true)
        assertTrue(enabled is ParseOutcome.Matched)
        val cand = (enabled as ParseOutcome.Matched).candidate
        assertTrue(cand.isBillDetailPage)
        assertEquals("18.90", cand.amount)
        assertEquals("expense", cand.txType)
        assertEquals("瑞幸咖啡", cand.merchant)
        assertEquals("零钱", cand.paymentMethod)
    }

    @Test
    fun parsesAlipayRefundAndWechatRedPacketAndTransfer() {
        val refundNodes = listOf(
            PageTextNode("退款成功", 360, 100, 720, 160),
            PageTextNode("+66.00", 360, 260, 720, 370),
            PageTextNode("收款方式", 80, 460, 280, 505),
            PageTextNode("花呗", 820, 460, 960, 505),
            PageTextNode("商品说明", 80, 540, 280, 585),
            PageTextNode("淘宝服饰退货", 560, 540, 960, 585),
        )
        val rOut = PaymentPageParser.parse(refundNodes, "ocr")
        assertTrue(rOut is ParseOutcome.Matched)
        val rCand = (rOut as ParseOutcome.Matched).candidate
        assertEquals("alipay", rCand.sourceApp)
        assertEquals("income", rCand.txType)
        assertEquals("66.00", rCand.amount)

        val redPacketNodes = listOf(
            PageTextNode("微信红包", 360, 100, 720, 160),
            PageTextNode("已存入零钱", 360, 200, 720, 245),
            PageTextNode("8.88", 380, 310, 700, 410),
            PageTextNode("元", 710, 350, 760, 400),
        )
        val rpOut = PaymentPageParser.parse(redPacketNodes, "ocr")
        assertTrue(rpOut is ParseOutcome.Matched)
        assertEquals("income", (rpOut as ParseOutcome.Matched).candidate.txType)
        assertEquals("8.88", (rpOut as ParseOutcome.Matched).candidate.amount)
    }

    @Test
    fun fixesOcrCharConfusionOnlyInOcrChannel() {
        val nodes = listOf(
            PageTextNode("支付宝", 400, 80, 680, 130),
            PageTextNode("支付成功", 380, 160, 700, 210),
            PageTextNode("¥1O8.50", 330, 300, 740, 420),
            PageTextNode("商户全称", 80, 520, 280, 565),
            PageTextNode("盒马鲜生", 620, 520, 960, 565),
        )
        val ocrRes = PaymentPageParser.parse(nodes, channel = "ocr")
        assertTrue(ocrRes is ParseOutcome.Matched)
        assertEquals("108.50", (ocrRes as ParseOutcome.Matched).candidate.amount)
        assertEquals("盒马鲜生", (ocrRes as ParseOutcome.Matched).candidate.merchant)
    }

    @Test
    fun rejectsPendingCheckoutAndOtpSensitiveScreens() {
        val checkout = listOf(
            PageTextNode("确认订单", 360, 100, 720, 160),
            PageTextNode("美团外卖", 120, 220, 420, 270),
            PageTextNode("¥45.00", 120, 320, 420, 420),
            PageTextNode("立即支付", 680, 1800, 1000, 1900),
        )
        val checkoutRes = PaymentPageParser.parse(checkout, "accessibility", "com.sankuai.meituan")
        assertTrue(checkoutRes is ParseOutcome.Skipped)
        assertEquals("pending_checkout", (checkoutRes as ParseOutcome.Skipped).reason)

        val otpScreen = listOf(
            PageTextNode("安全验证", 360, 100, 720, 160),
            PageTextNode("请输入手机短信验证码", 160, 260, 920, 320),
            PageTextNode("¥100.00", 360, 380, 720, 460),
        )
        val otpRes = PaymentPageParser.parse(otpScreen, "accessibility", "com.eg.android.AlipayGphone")
        assertTrue(otpRes is ParseOutcome.Skipped)
        assertEquals("sensitive_page", (otpRes as ParseOutcome.Skipped).reason)
    }

    @Test
    fun parsesEcommercePackagesForJdAndPdd() {
        val jdNodes = listOf(
            PageTextNode("支付成功", 360, 120, 720, 180),
            PageTextNode("实付 ¥299.00", 320, 300, 760, 420),
            PageTextNode("京东自营数码店", 300, 460, 780, 510),
        )
        val jd = PaymentPageParser.parse(jdNodes, "accessibility", "com.jingdong.app.mall")
        assertTrue(jd is ParseOutcome.Matched)
        assertEquals("jd", (jd as ParseOutcome.Matched).candidate.sourceApp)
        assertEquals("299.00", jd.candidate.amount)

        val pddNodes = listOf(
            PageTextNode("付款成功", 360, 120, 720, 180),
            PageTextNode("实付款", 220, 310, 360, 360),
            PageTextNode("¥19.90", 380, 290, 740, 400),
        )
        val pdd = PaymentPageParser.parse(pddNodes, "accessibility", "com.xunmeng.pinduoduo")
        assertTrue(pdd is ParseOutcome.Matched)
        assertEquals("pdd", (pdd as ParseOutcome.Matched).candidate.sourceApp)
        assertEquals("19.90", pdd.candidate.amount)
    }

    @Test
    fun parsesFigure1WechatTransferWithUnicodeDashAndCounterpartyReceived() {
        val nodes = listOf(
            PageTextNode("×", 40, 110, 95, 165),
            PageTextNode("转账-转给李青松", 320, 420, 760, 480),
            // 使用 Unicode en-dash 独立符号节点，并与较矮的负号和大字号金额分开。
            PageTextNode("–", 340, 565, 385, 610),
            PageTextNode("20.00", 392, 535, 740, 650),
            PageTextNode("当前状态", 80, 790, 260, 840),
            PageTextNode("对方已收钱", 360, 790, 580, 840),
            PageTextNode("转账说明", 80, 870, 260, 920),
            PageTextNode("微信转账", 360, 870, 540, 920),
            PageTextNode("转账时间", 80, 950, 260, 1000),
            PageTextNode("2026年12月30日 08:18:07", 360, 950, 860, 1000),
        )
        val outcome = PaymentPageParser.parse(nodes, "accessibility", "com.tencent.mm")
        assertTrue(outcome is ParseOutcome.Matched)
        val cand = (outcome as ParseOutcome.Matched).candidate
        assertEquals("wechat", cand.sourceApp)
        assertEquals("transfer", cand.pageKind)
        assertEquals("expense", cand.txType)
        assertEquals("20.00", cand.amount)
        assertEquals("李青松", cand.merchant)
    }

    @Test
    fun parsesFigure2AlipayBillDetailAndStripsNavigationArrow() {
        val nodes = listOf(
            PageTextNode("内蒙古明盈商贸有限公司", 240, 320, 840, 380),
            PageTextNode("-14.90", 340, 420, 740, 540),
            PageTextNode("已退款(¥ 1.88) >", 330, 570, 750, 620),
            PageTextNode("订单金额", 80, 770, 260, 820),
            PageTextNode("15.00", 380, 770, 520, 820),
            PageTextNode("支付宝随机抽立减", 80, 850, 360, 900),
            PageTextNode("-0.10", 380, 850, 510, 900),
            PageTextNode("支付时间", 80, 980, 260, 1030),
            PageTextNode("2026-12-28 11:48:47", 380, 980, 820, 1030),
            PageTextNode("付款方式", 80, 1060, 260, 1110),
            PageTextNode("建设银行储蓄卡(4732) >", 380, 1060, 920, 1110),
            PageTextNode("商品说明", 80, 1140, 260, 1190),
            PageTextNode("充电支付", 380, 1140, 580, 1190),
        )
        val outcome = PaymentPageParser.parse(nodes, "accessibility", "com.eg.android.AlipayGphone")
        assertTrue(outcome is ParseOutcome.Matched)
        val cand = (outcome as ParseOutcome.Matched).candidate
        assertEquals("alipay", cand.sourceApp)
        assertEquals("expense", cand.txType)
        assertEquals("14.90", cand.amount)
        assertEquals("建设银行储蓄卡(4732)", cand.paymentMethod)
        assertEquals("充电支付", cand.merchant)
    }

    @Test
    fun parsesHeaderlessWechatMerchantBillDetail() {
        val nodes = listOf(
            PageTextNode("瑞幸咖啡", 380, 300, 700, 360),
            PageTextNode("–18.00", 360, 400, 720, 510),
            PageTextNode("当前状态", 80, 620, 260, 670),
            PageTextNode("支付成功", 360, 620, 560, 670),
            PageTextNode("商户全称", 80, 700, 260, 750),
            PageTextNode("瑞幸咖啡有限公司", 360, 700, 800, 750),
            PageTextNode("支付方式", 80, 780, 260, 830),
            PageTextNode("零钱通", 360, 780, 520, 830),
        )
        val outcome = PaymentPageParser.parse(nodes, "accessibility", "com.tencent.mm")
        assertTrue(outcome is ParseOutcome.Matched)
        val cand = (outcome as ParseOutcome.Matched).candidate
        assertEquals("wechat", cand.sourceApp)
        assertEquals("expense", cand.txType)
        assertEquals("18.00", cand.amount)
        assertEquals("零钱通", cand.paymentMethod)
    }

    @Test
    fun parsesMinimalWechatPaidOrderScreenWithLogoNoiseAndSpacedYen() {
        val nodes = listOf(
            PageTextNode("支付成功", 420, 120, 680, 178),
            // 模拟商户头像内微字 OCR 碎片，height < 24 不应拉低行聚类阈值。
            PageTextNode("秦椒", 495, 392, 540, 410),
            PageTextNode("长安面馆", 542, 392, 600, 410),
            PageTextNode("秦椒长安面馆（**娣）", 310, 460, 770, 512),
            // 极简结果页将货币符号与大字号金额分开，无支付方式/无时间/无单号。
            PageTextNode("¥", 340, 595, 392, 650),
            PageTextNode("18.00", 408, 560, 735, 685),
            PageTextNode("完成", 460, 1860, 620, 1920),
        )
        val outcome = PaymentPageParser.parse(nodes, "ocr", "com.tencent.mm")
        assertTrue(outcome is ParseOutcome.Matched)
        val cand = (outcome as ParseOutcome.Matched).candidate
        assertEquals("wechat", cand.sourceApp)
        assertEquals("payment_result", cand.pageKind)
        assertEquals("expense", cand.txType)
        assertEquals("18.00", cand.amount)
        assertEquals("秦椒长安面馆（**娣）", cand.merchant)
    }
}
