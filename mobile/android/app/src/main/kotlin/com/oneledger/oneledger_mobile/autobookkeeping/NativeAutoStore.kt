package com.oneledger.oneledger_mobile.autobookkeeping

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * 原生 JSON 原子持久化存储（`filesDir/oneledger_auto/`）。
 *
 * 独立于 Flutter 引擎与 Drift 数据库运行，确保杀进程后无障碍/通知栏/截屏 OCR 仍拥有完整配置、
 * 账户/分类/规则快照、待同步入账队列、历史捕获记录与诊断日志。
 */
object NativeAutoStore {
    private const val DIR_NAME = "oneledger_auto"
    private const val FILE_CONFIG = "config.json"
    private const val FILE_SNAPSHOT = "catalog_snapshot.json"
    private const val FILE_CONFIRMED_QUEUE = "confirmed_queue.json"
    private const val FILE_HISTORY = "capture_history.json"
    private const val FILE_DIAGNOSTICS = "diagnostics.json"
    private const val FILE_PENDING_EDIT = "pending_edit_draft.json"
    private const val FILE_OVERLAY_THEME = "overlay_theme.json"
    private const val MAX_HISTORY = 50
    private const val MAX_DIAGNOSTICS = 40

    private val lock = Any()
    @Volatile
    private var rootDir: File? = null
    private var cachedConfig: AutoConfigState? = null
    private var cachedSnapshot: CatalogSnapshot? = null
    private var cachedOverlayTheme: OverlayThemeSnapshot? = null

    /** 使用 ApplicationContext 初始化存储根目录（幂等）。 */
    fun init(context: Context) {
        if (rootDir != null) return
        synchronized(lock) {
            if (rootDir == null) {
                val dir = File(context.applicationContext.filesDir, DIR_NAME)
                if (!dir.exists()) dir.mkdirs()
                rootDir = dir
            }
        }
    }

    /** 读取全局自动记账配置（首次安装默认开启主开关与账单详情识别，关闭悬浮球）。 */
    fun getConfig(context: Context): AutoConfigState {
        init(context)
        synchronized(lock) {
            cachedConfig?.let { return it }
            val json = readJsonObject(FILE_CONFIG)
            val parsed = if (json == null) {
                AutoConfigState()
            } else {
                AutoConfigState(
                    masterEnabled = json.optBoolean("masterEnabled", true),
                    recognizeBillDetail = json.optBoolean("recognizeBillDetail", true),
                    floatingBallEnabled = json.optBoolean("floatingBallEnabled", false),
                    defaultAccountId = json.optString("defaultAccountId").takeIf { it.isNotBlank() && it != "null" },
                    autoDismissSec = json.optInt("autoDismissSec", 15).coerceIn(8, 60),
                )
            }
            cachedConfig = parsed
            return parsed
        }
    }

    /** 原子保存全局自动记账配置。 */
    fun saveConfig(context: Context, config: AutoConfigState) {
        init(context)
        synchronized(lock) {
            cachedConfig = config
            val obj = JSONObject().apply {
                put("masterEnabled", config.masterEnabled)
                put("recognizeBillDetail", config.recognizeBillDetail)
                put("floatingBallEnabled", config.floatingBallEnabled)
                put("defaultAccountId", config.defaultAccountId ?: JSONObject.NULL)
                put("autoDismissSec", config.autoDismissSec)
            }
            writeAtomic(FILE_CONFIG, obj.toString())
        }
    }

    /** 读取 Flutter 同步过来的账户/分类/规则/商户学习/近期流水快照。 */
    fun getSnapshot(context: Context): CatalogSnapshot {
        init(context)
        synchronized(lock) {
            cachedSnapshot?.let { return it }
            val json = readJsonObject(FILE_SNAPSHOT)
            val snapshot = if (json == null) CatalogSnapshot() else parseSnapshot(json)
            cachedSnapshot = snapshot
            return snapshot
        }
    }

    /** 覆盖写入 Flutter 同步的快照，并合并原生新学到的商户分类映射。 */
    fun saveSnapshotFromMap(context: Context, raw: Map<*, *>) {
        init(context)
        synchronized(lock) {
            val incoming = JSONObject(raw)
            val parsed = parseSnapshot(incoming)
            val existingMap = cachedSnapshot?.merchantCategoryMap ?: readJsonObject(FILE_SNAPSHOT)?.let { parseSnapshot(it).merchantCategoryMap }.orEmpty()
            val mergedMap = LinkedHashMap<String, MerchantCategoryEntry>()
            mergedMap.putAll(parsed.merchantCategoryMap)
            for ((k, v) in existingMap) {
                val inc = mergedMap[k]
                if (inc == null || v.updatedAtMs > inc.updatedAtMs) {
                    mergedMap[k] = v
                }
            }
            val existingPmMap = cachedSnapshot?.paymentMethodAccountMap
                ?: readJsonObject(FILE_SNAPSHOT)?.let { parseSnapshot(it).paymentMethodAccountMap }.orEmpty()
            val mergedPmMap = LinkedHashMap<String, PaymentMethodAccountEntry>()
            mergedPmMap.putAll(parsed.paymentMethodAccountMap)
            for ((k, v) in existingPmMap) {
                val inc = mergedPmMap[k]
                if (inc == null || v.updatedAtMs > inc.updatedAtMs) {
                    mergedPmMap[k] = v
                }
            }
            val merged = parsed.copy(merchantCategoryMap = mergedMap, paymentMethodAccountMap = mergedPmMap)
            cachedSnapshot = merged
            writeAtomic(FILE_SNAPSHOT, serializeSnapshot(merged).toString())
            incoming.optJSONObject("overlayTheme")?.let { themeObj ->
                val themeParsed = parseOverlayTheme(themeObj)
                cachedOverlayTheme = themeParsed
                writeAtomic(FILE_OVERLAY_THEME, serializeOverlayTheme(themeParsed).toString())
            }
        }
    }

    /** 读取 Flutter 实时同步的浮卡主题快照（缺省回退跟随系统）。 */
    fun getOverlayTheme(context: Context): OverlayThemeSnapshot {
        init(context)
        synchronized(lock) {
            cachedOverlayTheme?.let { return it }
            val json = readJsonObject(FILE_OVERLAY_THEME)
            val parsed = if (json == null) OverlayThemeSnapshot() else parseOverlayTheme(json)
            cachedOverlayTheme = parsed
            return parsed
        }
    }

    /** 原子保存 Flutter 单独推送的浮卡主题配置（切换夜间/白天即时生效，不触发全量快照）。 */
    fun saveOverlayThemeFromMap(context: Context, raw: Map<*, *>) {
        init(context)
        synchronized(lock) {
            val parsed = parseOverlayTheme(JSONObject(raw))
            cachedOverlayTheme = parsed
            writeAtomic(FILE_OVERLAY_THEME, serializeOverlayTheme(parsed).toString())
        }
    }

    /** 原生端即时学习支付方式到账户的映射（如 `建设银行储蓄卡(4732) -> acc_ccb`）。 */
    fun learnPaymentMethodAccount(
        context: Context,
        paymentMethod: String?,
        accountId: String?,
        accountName: String?,
    ) {
        val key = AutoTextSanitizer.normalizePaymentMethodKey(paymentMethod)
        if (key.isEmpty() || accountId.isNullOrBlank()) return
        init(context)
        synchronized(lock) {
            val current = getSnapshot(context)
            val updated = LinkedHashMap(current.paymentMethodAccountMap)
            updated[key] = PaymentMethodAccountEntry(
                accountId = accountId,
                accountName = accountName.orEmpty(),
                updatedAtMs = System.currentTimeMillis(),
            )
            while (updated.size > 120) {
                val oldestKey = updated.entries.minByOrNull { it.value.updatedAtMs }?.key ?: break
                updated.remove(oldestKey)
            }
            val next = current.copy(paymentMethodAccountMap = updated)
            cachedSnapshot = next
            writeAtomic(FILE_SNAPSHOT, serializeSnapshot(next).toString())
        }
    }

    /** 原生端即时学习商户到分类的映射，使连续同商户捕获立即可用。 */
    fun learnMerchantCategory(
        context: Context,
        merchant: String?,
        categoryId: String?,
        categoryName: String?,
        flowType: String,
    ) {
        val key = AutoTextSanitizer.normalizeMerchantKey(merchant)
        if (key.isEmpty() || categoryId.isNullOrBlank()) return
        init(context)
        synchronized(lock) {
            val current = getSnapshot(context)
            val updated = LinkedHashMap(current.merchantCategoryMap)
            updated[key] = MerchantCategoryEntry(
                categoryId = categoryId,
                categoryName = categoryName.orEmpty(),
                flowType = flowType,
                updatedAtMs = System.currentTimeMillis(),
            )
            // 最多保留最近 300 条学习项防快照膨胀。
            while (updated.size > 300) {
                val oldestKey = updated.entries.minByOrNull { it.value.updatedAtMs }?.key ?: break
                updated.remove(oldestKey)
            }
            val next = current.copy(merchantCategoryMap = updated)
            cachedSnapshot = next
            writeAtomic(FILE_SNAPSHOT, serializeSnapshot(next).toString())
        }
    }

    /** 入队一条 Flutter 离线/被杀时已由用户或白名单确认的草稿。 */
    fun enqueueConfirmed(context: Context, draft: MatchedAutoDraft) {
        init(context)
        synchronized(lock) {
            val arr = readJsonArray(FILE_CONFIRMED_QUEUE) ?: JSONArray()
            arr.put(draftToJson(draft))
            writeAtomic(FILE_CONFIRMED_QUEUE, arr.toString())
        }
    }

    /** 原子取出并清空全部待同步确认草稿。 */
    fun drainConfirmedQueue(context: Context): List<Map<String, Any?>> {
        init(context)
        synchronized(lock) {
            val arr = readJsonArray(FILE_CONFIRMED_QUEUE) ?: return emptyList()
            val list = mutableListOf<Map<String, Any?>>()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                list.add(draftFromJson(obj).toWireMap())
            }
            writeAtomic(FILE_CONFIRMED_QUEUE, "[]")
            return list
        }
    }

    /** 写入或更新一条捕获历史记录（按 eventId 去重更新，上限 50 条）。 */
    fun upsertHistory(context: Context, draft: MatchedAutoDraft, status: String, message: String) {
        init(context)
        synchronized(lock) {
            val arr = readJsonArray(FILE_HISTORY) ?: JSONArray()
            val nextArr = JSONArray()
            val item = JSONObject().apply {
                put("draft", draftToJson(draft))
                put("status", status)
                put("message", message)
                put("handledAtMs", System.currentTimeMillis())
            }
            nextArr.put(item)
            for (i in 0 until arr.length()) {
                val old = arr.optJSONObject(i) ?: continue
                val oldId = old.optJSONObject("draft")?.optString("eventId")
                if (oldId != draft.eventId && nextArr.length() < MAX_HISTORY) {
                    nextArr.put(old)
                }
            }
            writeAtomic(FILE_HISTORY, nextArr.toString())
        }
    }

    /** 读取最近捕获历史供 Flutter 界面回显。 */
    fun getCaptureHistory(context: Context): List<Map<String, Any?>> {
        init(context)
        synchronized(lock) {
            val arr = readJsonArray(FILE_HISTORY) ?: return emptyList()
            val list = mutableListOf<Map<String, Any?>>()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val draftObj = obj.optJSONObject("draft") ?: continue
                list.add(
                    mapOf(
                        "draft" to draftFromJson(draftObj).toWireMap(),
                        "status" to obj.optString("status", "pending_confirm"),
                        "message" to obj.optString("message", ""),
                        "handledAtMs" to obj.optLong("handledAtMs", 0L),
                    ),
                )
            }
            return list
        }
    }

    /** 追加一条脱敏诊断日志（上限 40 条）。 */
    fun appendDiagnostic(context: Context, entry: AutoDiagnosticEntry) {
        init(context)
        synchronized(lock) {
            val arr = readJsonArray(FILE_DIAGNOSTICS) ?: JSONArray()
            val nextArr = JSONArray()
            nextArr.put(
                JSONObject().apply {
                    put("timestampMs", entry.timestampMs)
                    put("channel", entry.channel)
                    put("sourceApp", entry.sourceApp)
                    put("outcome", entry.outcome)
                    put("reason", entry.reason)
                    put("detail", AutoTextSanitizer.sanitizeSnippet(entry.detail, maxLen = 120))
                },
            )
            for (i in 0 until arr.length()) {
                if (nextArr.length() >= MAX_DIAGNOSTICS) break
                val old = arr.optJSONObject(i) ?: continue
                nextArr.put(old)
            }
            writeAtomic(FILE_DIAGNOSTICS, nextArr.toString())
        }
    }

    /** 读取全部脱敏诊断日志。 */
    fun getDiagnostics(context: Context): List<Map<String, Any?>> {
        init(context)
        synchronized(lock) {
            val arr = readJsonArray(FILE_DIAGNOSTICS) ?: return emptyList()
            val list = mutableListOf<Map<String, Any?>>()
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                list.add(
                    mapOf(
                        "timestampMs" to o.optLong("timestampMs", 0L),
                        "channel" to o.optString("channel"),
                        "sourceApp" to o.optString("sourceApp"),
                        "outcome" to o.optString("outcome"),
                        "reason" to o.optString("reason"),
                        "detail" to o.optString("detail"),
                    ),
                )
            }
            return list
        }
    }

    /** 清空脱敏诊断日志。 */
    fun clearDiagnostics(context: Context) {
        init(context)
        synchronized(lock) { writeAtomic(FILE_DIAGNOSTICS, "[]") }
    }

    /** 暂存用户点击浮卡「详情」后待 Flutter 预填的草稿。 */
    fun savePendingEditDraft(context: Context, draft: MatchedAutoDraft) {
        init(context)
        synchronized(lock) { writeAtomic(FILE_PENDING_EDIT, draftToJson(draft).toString()) }
    }

    /** 消费并清空待编辑预填草稿。 */
    fun consumePendingEditDraft(context: Context): Map<String, Any?>? {
        init(context)
        synchronized(lock) {
            val obj = readJsonObject(FILE_PENDING_EDIT) ?: return null
            File(rootDir, FILE_PENDING_EDIT).delete()
            return draftFromJson(obj).toWireMap()
        }
    }

    /** 将 [MatchedAutoDraft] 序列化为 JSON 字符串（供通知栏 PendingIntent 使用）。 */
    fun encodeDraftJson(draft: MatchedAutoDraft): String = draftToJson(draft).toString()

    /** 从 JSON 字符串反序列化 [MatchedAutoDraft]。 */
    fun decodeDraftJson(raw: String): MatchedAutoDraft? = try {
        draftFromJson(JSONObject(raw))
    } catch (_: Exception) {
        null
    }

    private fun draftToJson(d: MatchedAutoDraft): JSONObject = JSONObject().apply {
        put("eventId", d.eventId)
        put("idempotencyKey", d.idempotencyKey)
        put("ruleId", d.ruleId)
        put("ruleName", d.ruleName)
        put("txType", d.txType)
        put("amount", d.amount)
        put("merchant", d.merchant ?: JSONObject.NULL)
        put("paymentMethod", d.paymentMethod ?: JSONObject.NULL)
        put("note", d.note)
        put("sourceApp", d.sourceApp)
        put("sourceAppLabel", d.sourceAppLabel)
        put("channel", d.channel)
        put("action", d.action)
        put("accountId", d.accountId ?: JSONObject.NULL)
        put("accountName", d.accountName ?: JSONObject.NULL)
        put("categoryId", d.categoryId ?: JSONObject.NULL)
        put("categoryName", d.categoryName ?: JSONObject.NULL)
        put("occurredAtMs", d.occurredAtMs)
        put("source", d.source)
        put("isPossibleDuplicate", d.isPossibleDuplicate)
        put("duplicateHint", d.duplicateHint ?: JSONObject.NULL)
        put("rawSnippet", d.rawSnippet)
        put("title", d.title)
    }

    private fun draftFromJson(o: JSONObject): MatchedAutoDraft = MatchedAutoDraft(
        eventId = o.optString("eventId"),
        idempotencyKey = o.optString("idempotencyKey"),
        ruleId = o.optString("ruleId"),
        ruleName = o.optString("ruleName"),
        txType = o.optString("txType", "expense"),
        amount = o.optString("amount", "0.00"),
        merchant = o.optNullable("merchant"),
        paymentMethod = o.optNullable("paymentMethod"),
        note = o.optString("note"),
        sourceApp = o.optString("sourceApp", "other"),
        sourceAppLabel = o.optString("sourceAppLabel"),
        channel = o.optString("channel", "notification"),
        action = o.optString("action", "confirm_overlay"),
        accountId = o.optNullable("accountId"),
        accountName = o.optNullable("accountName"),
        categoryId = o.optNullable("categoryId"),
        categoryName = o.optNullable("categoryName"),
        occurredAtMs = o.optLong("occurredAtMs", System.currentTimeMillis()),
        source = o.optString("source", "auto_rule"),
        isPossibleDuplicate = o.optBoolean("isPossibleDuplicate", false),
        duplicateHint = o.optNullable("duplicateHint"),
        rawSnippet = o.optString("rawSnippet"),
        title = o.optString("title"),
    )

    private fun parseSnapshot(json: JSONObject): CatalogSnapshot {
        val accounts = mutableListOf<AccountSnapshot>()
        json.optJSONArray("accounts")?.let { arr ->
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                accounts.add(
                    AccountSnapshot(
                        id = o.optString("id"),
                        name = o.optString("name"),
                        accountType = o.optString("accountType", "bank"),
                        currency = o.optString("currency", "CNY"),
                        currentBalance = o.optString("currentBalance", "0.00").ifBlank { "0.00" },
                    ),
                )
            }
        }
        val categories = mutableListOf<CategorySnapshot>()
        json.optJSONArray("categories")?.let { arr ->
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                categories.add(
                    CategorySnapshot(
                        id = o.optString("id"),
                        parentId = o.optNullable("parentId"),
                        name = o.optString("name"),
                        displayName = o.optString("displayName", o.optString("name")),
                        flowType = o.optString("flowType", "expense"),
                        txCount = o.optInt("txCount", 0),
                        icon = o.optNullable("icon"),
                    ),
                )
            }
        }
        val rules = mutableListOf<RuleSnapshot>()
        json.optJSONArray("rules")?.let { arr ->
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                rules.add(
                    RuleSnapshot(
                        ruleId = o.optString("rule_id"),
                        name = o.optString("name"),
                        channelFilter = o.optString("channel_filter", "any"),
                        sourceAppFilter = o.optString("source_app_filter", "any"),
                        keywords = o.optStringList("keywords"),
                        excludeKeywords = o.optStringList("exclude_keywords"),
                        txType = o.optString("tx_type", "expense"),
                        action = o.optString("action", "confirm_overlay"),
                        enabled = o.optBoolean("enabled", true),
                        maxAmount = o.optNullable("max_amount"),
                        defaultAccountId = o.optNullable("default_account_id"),
                        defaultCategoryId = o.optNullable("default_category_id"),
                        defaultCategoryName = o.optNullable("default_category_name"),
                        noteTemplate = o.optNullable("note_template"),
                    ),
                )
            }
        }
        val merchantMap = LinkedHashMap<String, MerchantCategoryEntry>()
        json.optJSONObject("merchantCategoryMap")?.let { mapObj ->
            val keys = mapObj.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                val v = mapObj.optJSONObject(k) ?: continue
                merchantMap[k] = MerchantCategoryEntry(
                    categoryId = v.optString("categoryId"),
                    categoryName = v.optString("categoryName"),
                    flowType = v.optString("flowType", "expense"),
                    updatedAtMs = v.optLong("updatedAtMs", 0L),
                )
            }
        }
        val pmMap = LinkedHashMap<String, PaymentMethodAccountEntry>()
        json.optJSONObject("paymentMethodAccountMap")?.let { mapObj ->
            val keys = mapObj.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                val v = mapObj.optJSONObject(k) ?: continue
                pmMap[k] = PaymentMethodAccountEntry(
                    accountId = v.optString("accountId"),
                    accountName = v.optString("accountName"),
                    updatedAtMs = v.optLong("updatedAtMs", 0L),
                )
            }
        }
        val recent = mutableListOf<RecentTxDigest>()
        json.optJSONArray("recentTransactions")?.let { arr ->
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                recent.add(
                    RecentTxDigest(
                        txType = o.optString("txType", "expense"),
                        amount = o.optString("amount", "0.00"),
                        occurredAtMs = o.optLong("occurredAtMs", 0L),
                        note = o.optString("note"),
                    ),
                )
            }
        }
        return CatalogSnapshot(accounts, categories, rules, merchantMap, pmMap, recent)
    }

    private fun serializeSnapshot(s: CatalogSnapshot): JSONObject = JSONObject().apply {
        put("accounts", JSONArray().apply {
            for (a in s.accounts) {
                put(JSONObject().apply {
                    put("id", a.id); put("name", a.name); put("accountType", a.accountType)
                    put("currency", a.currency); put("currentBalance", a.currentBalance)
                })
            }
        })
        put("categories", JSONArray().apply {
            for (c in s.categories) {
                put(JSONObject().apply {
                    put("id", c.id); put("parentId", c.parentId ?: JSONObject.NULL)
                    put("name", c.name); put("displayName", c.displayName); put("flowType", c.flowType)
                    put("txCount", c.txCount); put("icon", c.icon ?: JSONObject.NULL)
                })
            }
        })
        put("rules", JSONArray().apply {
            for (r in s.rules) {
                put(JSONObject().apply {
                    put("rule_id", r.ruleId); put("name", r.name)
                    put("channel_filter", r.channelFilter); put("source_app_filter", r.sourceAppFilter)
                    put("keywords", JSONArray(r.keywords)); put("exclude_keywords", JSONArray(r.excludeKeywords))
                    put("tx_type", r.txType); put("action", r.action); put("enabled", r.enabled)
                    put("max_amount", r.maxAmount ?: JSONObject.NULL)
                    put("default_account_id", r.defaultAccountId ?: JSONObject.NULL)
                    put("default_category_id", r.defaultCategoryId ?: JSONObject.NULL)
                    put("default_category_name", r.defaultCategoryName ?: JSONObject.NULL)
                    put("note_template", r.noteTemplate ?: JSONObject.NULL)
                })
            }
        })
        put("merchantCategoryMap", JSONObject().apply {
            for ((k, v) in s.merchantCategoryMap) {
                put(k, JSONObject().apply {
                    put("categoryId", v.categoryId); put("categoryName", v.categoryName)
                    put("flowType", v.flowType); put("updatedAtMs", v.updatedAtMs)
                })
            }
        })
        put("paymentMethodAccountMap", JSONObject().apply {
            for ((k, v) in s.paymentMethodAccountMap) {
                put(k, JSONObject().apply {
                    put("accountId", v.accountId); put("accountName", v.accountName)
                    put("updatedAtMs", v.updatedAtMs)
                })
            }
        })
        put("recentTransactions", JSONArray().apply {
            for (tx in s.recentTransactions) {
                put(JSONObject().apply {
                    put("txType", tx.txType); put("amount", tx.amount)
                    put("occurredAtMs", tx.occurredAtMs); put("note", tx.note)
                })
            }
        })
    }

    private fun parseOverlayTheme(o: JSONObject): OverlayThemeSnapshot = OverlayThemeSnapshot(
        themeMode = o.optString("themeMode", "system").lowercase().let {
            if (it == "light" || it == "dark") it else "system"
        },
        cornerRadiusDp = o.optInt("cornerRadiusDp", 18).coerceIn(8, 24),
        privacyMode = o.optBoolean("privacyMode", false),
        light = o.optJSONObject("light")?.let { parsePaletteTokens(it) },
        dark = o.optJSONObject("dark")?.let { parsePaletteTokens(it) },
    )

    private fun parsePaletteTokens(o: JSONObject): OverlayPaletteTokens? = try {
        // ARGB 32 位色值可能大于 Int.MAX_VALUE，统一经 optLong().toInt() 防溢出。
        OverlayPaletteTokens(
            surface = o.optLong("surface").toInt(),
            surfaceRaised = o.optLong("surfaceRaised").toInt(),
            surfaceFloating = o.optLong("surfaceFloating").toInt(),
            primary = o.optLong("primary").toInt(),
            primaryContainer = o.optLong("primaryContainer").toInt(),
            onPrimary = o.optLong("onPrimary").toInt(),
            primaryOnSurface = o.optLong("primaryOnSurface").toInt(),
            text = o.optLong("text").toInt(),
            textDim = o.optLong("textDim").toInt(),
            rimBorder = o.optLong("rimBorder").toInt(),
            income = o.optLong("income").toInt(),
            warning = o.optLong("warning").toInt(),
        )
    } catch (_: Exception) {
        null
    }

    private fun serializeOverlayTheme(t: OverlayThemeSnapshot): JSONObject = JSONObject().apply {
        put("themeMode", t.themeMode)
        put("cornerRadiusDp", t.cornerRadiusDp)
        put("privacyMode", t.privacyMode)
        t.light?.let { put("light", serializePaletteTokens(it)) }
        t.dark?.let { put("dark", serializePaletteTokens(it)) }
    }

    private fun serializePaletteTokens(p: OverlayPaletteTokens): JSONObject = JSONObject().apply {
        put("surface", p.surface.toLong() and 0xFFFFFFFFL)
        put("surfaceRaised", p.surfaceRaised.toLong() and 0xFFFFFFFFL)
        put("surfaceFloating", p.surfaceFloating.toLong() and 0xFFFFFFFFL)
        put("primary", p.primary.toLong() and 0xFFFFFFFFL)
        put("primaryContainer", p.primaryContainer.toLong() and 0xFFFFFFFFL)
        put("onPrimary", p.onPrimary.toLong() and 0xFFFFFFFFL)
        put("primaryOnSurface", p.primaryOnSurface.toLong() and 0xFFFFFFFFL)
        put("text", p.text.toLong() and 0xFFFFFFFFL)
        put("textDim", p.textDim.toLong() and 0xFFFFFFFFL)
        put("rimBorder", p.rimBorder.toLong() and 0xFFFFFFFFL)
        put("income", p.income.toLong() and 0xFFFFFFFFL)
        put("warning", p.warning.toLong() and 0xFFFFFFFFL)
    }

    private fun readJsonObject(name: String): JSONObject? = try {
        val file = File(rootDir, name)
        if (file.exists()) JSONObject(file.readText(Charsets.UTF_8)) else null
    } catch (_: Exception) {
        null
    }

    private fun readJsonArray(name: String): JSONArray? = try {
        val file = File(rootDir, name)
        if (file.exists()) JSONArray(file.readText(Charsets.UTF_8)) else null
    } catch (_: Exception) {
        null
    }

    private fun writeAtomic(name: String, content: String) {
        val dir = rootDir ?: return
        val target = File(dir, name)
        val tmp = File(dir, "$name.tmp")
        tmp.writeText(content, Charsets.UTF_8)
        if (!tmp.renameTo(target)) {
            target.writeText(content, Charsets.UTF_8)
            tmp.delete()
        }
    }

    private fun JSONObject.optNullable(key: String): String? {
        if (!has(key) || isNull(key)) return null
        return optString(key).takeIf { it.isNotBlank() && it != "null" }
    }

    private fun JSONObject.optStringList(key: String): List<String> {
        val arr = optJSONArray(key) ?: return emptyList()
        val list = mutableListOf<String>()
        for (i in 0 until arr.length()) {
            val s = arr.optString(i).trim()
            if (s.isNotEmpty()) list.add(s)
        }
        return list
    }
}
