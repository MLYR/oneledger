package com.oneledger.oneledger_mobile.autobookkeeping

import java.util.UUID

/**
 * 原生规则匹配、4 级账户自动映射与 3 级智能分类推导引擎（纯 Kotlin）。
 *
 * 与 Dart 端规则字段完全同构；所有金额比较基于 `BigDecimal`。
 */
object NativeSmartMatcher {

    // 常见中文商户/场景到用户分类名的关键词映射表（仅匹配用户已有分类，不强造新分类）。
    private val builtinCategoryKeywords: List<Pair<List<String>, List<String>>> = listOf(
        listOf("星巴克", "瑞幸", "霸王茶姬", "喜茶", "奈雪", "蜜雪冰城", "咖啡", "奶茶", "茶饮") to
            listOf("咖啡", "饮品", "奶茶", "餐饮", "美食", "三餐"),
        listOf("美团外卖", "饿了么", "外卖", "麦当劳", "肯德基", "汉堡王", "必胜客", "海底捞", "食堂", "餐厅", "烤肉", "火锅", "面馆", "包子", "早餐", "午餐", "晚餐") to
            listOf("外卖", "餐饮", "美食", "吃饭", "三餐"),
        listOf("滴滴", "高德打车", "花小猪", "出租车", "打车", "地铁", "公交", "12306", "高铁", "火车", "机票", "加油", "中石化", "中石油", "ETC", "高速", "停车", "哈啰", "青桔", "骑行") to
            listOf("交通", "出行", "打车", "车费", "通勤"),
        listOf("淘宝", "天猫", "京东", "拼多多", "抖音商城", "盒马", "山姆", "超市", "便利店", "7-11", "全家", "罗森", "屈臣氏", "永辉", "购物", "服饰") to
            listOf("购物", "超市", "日用", "消费", "百货"),
        listOf("电费", "水费", "燃气", "物业", "话费", "宽带", "移动", "联通", "电信", "房租", "生活缴费") to
            listOf("缴费", "住房", "通讯", "水电", "日用", "居住"),
        listOf("医院", "药店", "诊所", "挂号", "医疗", "大药房", "药房", "体检") to
            listOf("医疗", "健康", "药品"),
        listOf("猫眼", "淘票票", "电影", "影城", "腾讯视频", "爱奇艺", "优酷", "网易云", "QQ音乐", "Steam", "游戏", "会员", "B站") to
            listOf("娱乐", "休闲", "会员", "电影", "游戏"),
        listOf("工资", "薪资", "奖金", "年终", "报销", "发薪") to
            listOf("工资", "薪资", "收入", "奖金"),
        listOf("退款", "退货", "退费") to
            listOf("退款", "其他收入", "其他"),
        listOf("红包", "转账") to
            listOf("红包", "人情", "转账", "其他"),
    )

    /** 若快照未同步任何规则，使用与 Dart 端同口径的安全兜底规则（一律弹浮卡确认）。 */
    private val fallbackRules = listOf(
        RuleSnapshot(
            ruleId = "fallback_all_confirm",
            name = "默认自动记账确认",
            channelFilter = "any",
            sourceAppFilter = "any",
            keywords = emptyList(),
            excludeKeywords = listOf("验证码", "动态码"),
            txType = "expense",
            action = "confirm_overlay",
            enabled = true,
            maxAmount = null,
            defaultAccountId = null,
            defaultCategoryId = null,
            defaultCategoryName = null,
            noteTemplate = null,
        ),
    )

    /**
     * 匹配候选单并填充账户、分类与重复告警状态。
     * 注意：一旦判定 `isPossibleDuplicate == true`，强制降级为 `confirm_overlay`，严禁静默直写。
     */
    fun match(
        candidate: ParsedBillCandidate,
        snapshot: CatalogSnapshot,
        config: AutoConfigState,
        dedupResult: CrossChannelDedup.DedupResult,
        nowMs: Long = System.currentTimeMillis(),
    ): MatchedAutoDraft? {
        val activeRules = if (snapshot.rules.isEmpty()) fallbackRules else snapshot.rules
        val sortedRules = activeRules
            .filter { it.enabled }
            // 先按动作优先级，再按来源应用/渠道特异度排序，防止全通道泛化规则劫持指定 App 规则。
            .sortedWith(
                compareBy<RuleSnapshot>(
                    { actionPriority(it.action) },
                    { if (it.sourceAppFilter == "any") 1 else 0 },
                    { if (it.channelFilter == "any") 1 else 0 },
                ),
            )

        val combined = "${candidate.sourceAppLabel} ${candidate.merchant.orEmpty()} ${candidate.note.orEmpty()} ${candidate.rawSnippet}"
        val matchedRule = sortedRules.firstOrNull { rule ->
            matchesChannel(rule.channelFilter, candidate.channel) &&
                matchesSourceApp(rule.sourceAppFilter, candidate.sourceApp) &&
                rule.excludeKeywords.none { kw -> kw.isNotBlank() && combined.contains(kw) } &&
                (rule.keywords.isEmpty() || rule.keywords.any { kw -> kw.isNotBlank() && combined.contains(kw) }) &&
                !AutoTextSanitizer.exceedsAmountLimit(candidate.amount, rule.maxAmount)
        } ?: return null

        val isDup = dedupResult is CrossChannelDedup.DedupResult.AllowWithWarning
        val dupHint = (dedupResult as? CrossChannelDedup.DedupResult.AllowWithWarning)?.hint
        val effectiveAction = if (isDup && matchedRule.action == "silent_auto_save") {
            "confirm_overlay"
        } else {
            matchedRule.action
        }

        val resolvedAccount = resolveAccount(candidate, matchedRule, snapshot, config)
        val resolvedCategory = resolveCategory(candidate, matchedRule, snapshot)
        val note = resolveNote(candidate, matchedRule)
        val uuid = UUID.randomUUID().toString()

        return MatchedAutoDraft(
            eventId = "auto_${nowMs}_${uuid.take(8)}",
            idempotencyKey = uuid,
            ruleId = matchedRule.ruleId,
            ruleName = matchedRule.name,
            txType = candidate.txType,
            amount = candidate.amount,
            merchant = candidate.merchant,
            paymentMethod = candidate.paymentMethod,
            note = note,
            sourceApp = candidate.sourceApp,
            sourceAppLabel = candidate.sourceAppLabel,
            channel = candidate.channel,
            action = effectiveAction,
            accountId = resolvedAccount?.id,
            accountName = resolvedAccount?.name,
            categoryId = resolvedCategory?.id,
            categoryName = resolvedCategory?.displayName ?: resolvedRuleCategoryFallback(matchedRule),
            occurredAtMs = candidate.occurredAtMs,
            source = sourceCodeForApp(candidate.sourceApp, candidate.channel),
            isPossibleDuplicate = isDup,
            duplicateHint = dupHint,
            rawSnippet = candidate.rawSnippet,
            title = "${candidate.sourceAppLabel} · ${channelDisplayLabel(candidate.channel)}",
        )
    }

    private val subProductKeywords = listOf("余额宝", "零钱通", "花呗", "白条", "零钱")
    private val tailDigitsRegex = Regex("(\\d{4})")
    private val knownBankNames = listOf(
        "招商银行", "建设银行", "工商银行", "农业银行", "中国银行", "交通银行",
        "邮政储蓄银行", "中信银行", "广发银行", "平安银行", "兴业银行", "光大银行",
        "浦发银行", "民生银行", "华夏银行", "北京银行", "上海银行",
    )

    /**
     * 5 级加权账户自动映射：
     * 0. 历史支付方式学习（`paymentMethod -> accountId`）
     * 1. 规则显式绑定账户
     * 2. 加权支付方式匹配（严格隔离信用卡/储蓄卡，尾号 > 子产品 > 银行全称别名长度 > 类型对齐）
     * 3. 来源 App 精确匹配（微信零钱 / 支付宝主账户）
     * 4. 全局默认账户 / 首个活跃账户
     */
    fun resolveAccount(
        candidate: ParsedBillCandidate,
        rule: RuleSnapshot,
        snapshot: CatalogSnapshot,
        config: AutoConfigState,
    ): AccountSnapshot? {
        val accounts = snapshot.accounts
        if (accounts.isEmpty()) return null

        // 0. 历史支付方式学习优先
        val pmKey = AutoTextSanitizer.normalizePaymentMethodKey(candidate.paymentMethod)
        if (pmKey.isNotEmpty()) {
            snapshot.paymentMethodAccountMap[pmKey]?.let { learned ->
                accounts.firstOrNull { it.id == learned.accountId }?.let { return it }
            }
        }

        // 1. 规则显式绑定账户
        if (!rule.defaultAccountId.isNullOrBlank()) {
            accounts.firstOrNull { it.id == rule.defaultAccountId }?.let { return it }
        }

        // 2. 加权支付方式匹配
        val pmClean = AutoTextSanitizer.cleanPaymentMethodText(candidate.paymentMethod)
        if (pmClean.isNotEmpty()) {
            val pmNorm = AutoTextSanitizer.normalizeBankAliases(pmClean.lowercase())
            val isCredit = pmNorm.contains("信用卡") || pmNorm.contains("花呗") ||
                pmNorm.contains("白条") || pmNorm.contains("贷记卡")
            val isDebit = pmNorm.contains("储蓄卡") || pmNorm.contains("借记卡")
            val tail = tailDigitsRegex.find(pmClean)?.groupValues?.getOrNull(1)
            val pmBank = knownBankNames.firstOrNull { pmNorm.contains(it) }

            var bestAcc: AccountSnapshot? = null
            var bestScore = 0
            for (acc in accounts) {
                if (isCredit && acc.accountType == "bank") continue
                if (isDebit && acc.accountType == "credit_card") continue

                val accNorm = AutoTextSanitizer.normalizeBankAliases(acc.name.lowercase())
                var score = 0
                if (tail != null && acc.name.contains(tail)) {
                    score += 200
                }
                for (sub in subProductKeywords) {
                    if (pmNorm.contains(sub) && accNorm.contains(sub)) {
                        score += 120
                    }
                }
                // 全称精确包含按长度加权，保证「招商银行储蓄卡」胜过「招商银行」、「支付宝余额宝」胜过「支付宝」。
                if (accNorm.isNotEmpty() && pmNorm.contains(accNorm)) {
                    score += accNorm.length * 15
                } else if (pmNorm.isNotEmpty() && accNorm.contains(pmNorm)) {
                    score += pmNorm.length * 15
                } else if (pmBank != null && accNorm.contains(pmBank)) {
                    score += pmBank.length * 15
                } else if (pmBank != null) {
                    // 银行前缀简称匹配（如 `招商信用卡` 对应 `招商银行信用卡`）。
                    val shortBank = pmBank.removeSuffix("银行")
                    if (shortBank.length >= 2 && accNorm.contains(shortBank)) {
                        score += shortBank.length * 15
                    }
                }
                // 信用卡/储蓄卡类别与账户名称匹配时追加权重，确保零误配。
                if (isCredit && acc.accountType == "credit_card" && score > 0) score += 45
                if (isDebit && acc.accountType == "bank" && score > 0) score += 25
                if (isDebit && accNorm.contains("储蓄卡") && score > 0) score += 35
                if (isCredit && accNorm.contains("信用卡") && score > 0) score += 35

                if (score > bestScore) {
                    bestScore = score
                    bestAcc = acc
                }
            }
            if (bestAcc != null && bestScore > 0) return bestAcc
        }

        // 3. 来源 App 匹配（不强行猜无关银行，支付宝优先「支付宝」主户、微信优先「微信零钱」）
        val appMatch = when (candidate.sourceApp) {
            "wechat" -> accounts.firstOrNull { it.name == "微信零钱" }
                ?: accounts.firstOrNull { it.accountType == "wechat" || it.name.contains("微信") }
            "alipay" -> accounts.firstOrNull { it.name == "支付宝" }
                ?: accounts.firstOrNull { it.accountType == "alipay" || it.name.contains("支付宝") }
            "unionpay", "bank" -> accounts.firstOrNull { it.accountType == "bank" || it.accountType == "credit_card" }
            else -> null
        }
        if (appMatch != null) return appMatch

        // 4. 全局默认账户或首个未归档账户
        if (!config.defaultAccountId.isNullOrBlank()) {
            accounts.firstOrNull { it.id == config.defaultAccountId }?.let { return it }
        }
        return accounts.first()
    }

    /** 3 级智能分类推导：历史商户学习 > 规则默认分类 > 内置中文词库匹配用户分类树。 */
    fun resolveCategory(
        candidate: ParsedBillCandidate,
        rule: RuleSnapshot,
        snapshot: CatalogSnapshot,
    ): CategorySnapshot? {
        val typedCategories = snapshot.categories.filter { it.flowType == candidate.txType }
        if (typedCategories.isEmpty()) return null

        // 1. 历史商户学习优先（先精确键，再包含模糊匹配）
        val merchantKey = AutoTextSanitizer.normalizeMerchantKey(candidate.merchant)
        if (merchantKey.isNotEmpty()) {
            snapshot.merchantCategoryMap[merchantKey]?.takeIf { it.flowType == candidate.txType }?.let { learned ->
                typedCategories.firstOrNull { it.id == learned.categoryId }?.let { return it }
            }
            val partial = snapshot.merchantCategoryMap.entries.firstOrNull { (key, entry) ->
                entry.flowType == candidate.txType && key.length >= 2 &&
                    (merchantKey.contains(key) || key.contains(merchantKey))
            }?.value
            if (partial != null) {
                typedCategories.firstOrNull { it.id == partial.categoryId }?.let { return it }
            }
        }

        // 2. 命中规则默认分类
        if (!rule.defaultCategoryId.isNullOrBlank()) {
            typedCategories.firstOrNull { it.id == rule.defaultCategoryId }?.let { return it }
        }
        if (!rule.defaultCategoryName.isNullOrBlank()) {
            val targetName = rule.defaultCategoryName.trim()
            typedCategories.firstOrNull {
                it.name == targetName || it.displayName.contains(targetName)
            }?.let { return it }
        }

        // 3. 内置中文商户/场景词库匹配现有分类树
        val searchText = "${candidate.merchant.orEmpty()} ${candidate.note.orEmpty()} ${candidate.rawSnippet}"
        for ((merchantWords, categoryCandidates) in builtinCategoryKeywords) {
            if (merchantWords.none { searchText.contains(it) }) continue
            for (catWord in categoryCandidates) {
                typedCategories.firstOrNull { it.name.contains(catWord) || it.displayName.contains(catWord) }
                    ?.let { return it }
            }
        }
        return null
    }

    private fun resolveNote(candidate: ParsedBillCandidate, rule: RuleSnapshot): String {
        val template = rule.noteTemplate?.trim()
        if (!template.isNullOrEmpty() && candidate.merchant.isNullOrBlank()) return template
        if (!candidate.merchant.isNullOrBlank()) {
            return "${candidate.sourceAppLabel} · ${candidate.merchant}"
        }
        return candidate.note ?: "${candidate.sourceAppLabel}自动识别"
    }

    private fun resolvedRuleCategoryFallback(rule: RuleSnapshot): String? =
        rule.defaultCategoryName?.takeIf { it.isNotBlank() }

    private fun matchesChannel(filter: String, channel: String): Boolean {
        if (channel == "simulation") return true
        return filter == "any" || filter == channel
    }

    private fun matchesSourceApp(filter: String, sourceApp: String): Boolean =
        filter == "any" || filter == sourceApp

    private fun actionPriority(action: String): Int = when (action) {
        "silent_auto_save" -> 0
        "confirm_overlay" -> 1
        "record_only" -> 2
        else -> 3
    }
}
