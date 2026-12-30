package com.oneledger.oneledger_mobile.autobookkeeping

/** 洞见账方向 C 全量 50 枚分类 + 7 渠道 24×24 几何表（与 Web / Flutter 100% 同源）。 */
object OverlayIconRegistry {
    data class Dot(val cx: Float, val cy: Float, val r: Float)
    data class GlyphSpec(val strokes: List<String>, val dots: List<Dot>)

    val categoryGlyphs: Map<String, GlyphSpec> = mapOf(
        "fork-spoon" to GlyphSpec(listOf("M3.8 11.5H20.2A8.2 7.5 0 0 1 12 19A8.2 7.5 0 0 1 3.8 11.5Z", "M8.4 20.6H15.6", "M9.6 3.8V8.4", "M13.4 3.8V8.4"), listOf(Dot(16.8f, 6.8f, 1.3f))),
        "subway" to GlyphSpec(listOf("M8.8 3.4 H15.2 A3.4 3.4 0 0 1 18.6 6.8 V13.4 A3.4 3.4 0 0 1 15.2 16.8 H8.8 A3.4 3.4 0 0 1 5.4 13.4 V6.8 A3.4 3.4 0 0 1 8.8 3.4 Z", "M5.4 10.6H18.6", "M8.8 16.8L5.8 20.4", "M15.2 16.8L18.2 20.4", "M6.8 19.6H17.2"), listOf(Dot(9.2f, 13.8f, 1.15f))),
        "shopping" to GlyphSpec(listOf("M5 8.6H19L20 18.4A2.2 2.2 0 0 1 17.8 20.6H6.2A2.2 2.2 0 0 1 4 18.4Z", "M8.4 8.6V6.8A3.6 3.6 0 0 1 15.6 6.8V8.6"), listOf(Dot(12f, 14.6f, 1.55f))),
        "home" to GlyphSpec(listOf("M3.2 10.8L12 3.4L20.8 10.8", "M5.4 9.2V18.4A2.2 2.2 0 0 0 7.6 20.6H16.4A2.2 2.2 0 0 0 18.6 18.4V9.2", "M9.6 20.6V15.6A2.4 2.4 0 0 1 14.4 15.6V20.6"), listOf(Dot(12f, 10.2f, 1.15f))),
        "game-ps" to GlyphSpec(listOf("M8 6.8 H16 A5 5 0 0 1 21 11.8 V12.2 A5 5 0 0 1 16 17.2 H8 A5 5 0 0 1 3 12.2 V11.8 A5 5 0 0 1 8 6.8 Z", "M8.2 9.8V14.2", "M6 12H10.4"), listOf(Dot(15.8f, 11.2f, 1.4f))),
        "hospital" to GlyphSpec(listOf("M6.4 7 H17.6 A2.8 2.8 0 0 1 20.4 9.8 V17.2 A2.8 2.8 0 0 1 17.6 20 H6.4 A2.8 2.8 0 0 1 3.6 17.2 V9.8 A2.8 2.8 0 0 1 6.4 7 Z", "M8.6 7V5.4A1.6 1.6 0 0 1 10.2 3.8H13.8A1.6 1.6 0 0 1 15.4 5.4V7", "M12 10.6V16.4", "M9.1 13.5H14.9"), listOf(Dot(17.4f, 4.8f, 1.15f))),
        "book-open" to GlyphSpec(listOf("M3.2 6.2C5.8 5.2 9 5.3 12 7C15 5.3 18.2 5.2 20.8 6.2V18.4C18.2 17.4 15 17.5 12 19.2C9 17.5 5.8 17.4 3.2 18.4Z", "M12 7V19.2"), listOf(Dot(16.4f, 10.6f, 1.25f))),
        "gift" to GlyphSpec(listOf("M4.8 8.6 H19.2 A1.2 1.2 0 0 1 20.4 9.8 V11 A1.2 1.2 0 0 1 19.2 12.2 H4.8 A1.2 1.2 0 0 1 3.6 11 V9.8 A1.2 1.2 0 0 1 4.8 8.6 Z", "M5.4 12.2V18.8A1.6 1.6 0 0 0 7 20.4H17A1.6 1.6 0 0 0 18.6 18.8V12.2", "M12 8.6V20.4", "M12 8.6C10.5 5.8 7.4 5.8 7.4 7.5C7.4 8.6 9.5 8.6 12 8.6Z", "M12 8.6C13.5 5.8 16.6 5.8 16.6 7.5C16.6 8.6 14.5 8.6 12 8.6Z"), listOf(Dot(12f, 4.8f, 1.25f))),
        "wallet" to GlyphSpec(listOf("M4.6 7.2V5.6A1.6 1.6 0 0 1 6.2 4H17A1.6 1.6 0 0 1 18.6 5.6V7.2", "M6.2 7.2 H17.8 A2.8 2.8 0 0 1 20.6 10 V17 A2.8 2.8 0 0 1 17.8 19.8 H6.2 A2.8 2.8 0 0 1 3.4 17 V10 A2.8 2.8 0 0 1 6.2 7.2 Z", "M15 11.8H20.6V15.2H15A1.7 1.7 0 0 1 15 11.8Z"), listOf(Dot(16.2f, 13.5f, 1.05f))),
        "briefcase" to GlyphSpec(listOf("M6 7.6 H18 A2.6 2.6 0 0 1 20.6 10.2 V17.2 A2.6 2.6 0 0 1 18 19.8 H6 A2.6 2.6 0 0 1 3.4 17.2 V10.2 A2.6 2.6 0 0 1 6 7.6 Z", "M9 7.6V5.6A1.6 1.6 0 0 1 10.6 4H13.4A1.6 1.6 0 0 1 15 5.6V7.6", "M3.6 12.6H20.4"), listOf(Dot(12f, 13.2f, 1.35f))),
        "chart-line" to GlyphSpec(listOf("M4 4.4V18.2A1.6 1.6 0 0 0 5.6 19.8H20", "M7.4 15.2L11 11.4L14.2 14.2L18.4 9.2"), listOf(Dot(19.2f, 8f, 1.45f))),
        "coins" to GlyphSpec(listOf("M4.4 13.6 A5.2 5.2 0 1 0 14.8 13.6 A5.2 5.2 0 1 0 4.4 13.6 Z", "M13.2 8.8A5.2 5.2 0 1 1 14.8 15.8"), listOf(Dot(9.6f, 13.6f, 1.45f))),
        "breakfast" to GlyphSpec(listOf("M4.2 12.4A4.6 4.6 0 0 1 10.2 6.8A4.2 4.2 0 0 1 17.8 8.8A4 4 0 0 1 19.2 15.4A4.4 4.4 0 0 1 12.4 19.2A4.6 4.6 0 0 1 4.2 12.4Z", "M8.6 3V4.4", "M12 2.4V3.8", "M15.4 3V4.4"), listOf(Dot(12f, 12.6f, 2.3f))),
        "dining" to GlyphSpec(listOf("M5.8 13.4 A6.2 6.2 0 1 0 18.2 13.4 A6.2 6.2 0 1 0 5.8 13.4 Z", "M4.2 5.8V19.6", "M19.8 5.8V19.6"), listOf(Dot(12f, 13.4f, 1.75f))),
        "coffee" to GlyphSpec(listOf("M4.4 9H16.6V14.4A5.8 5.8 0 0 1 10.8 20.2H10.2A5.8 5.8 0 0 1 4.4 14.4Z", "M16.6 10.6H18.4A2.5 2.5 0 0 1 18.4 15.6H16.6", "M8 4.2V6"), listOf(Dot(12.4f, 5f, 1.3f))),
        "groceries" to GlyphSpec(listOf("M4.6 10.4H19.4L18.2 18.4A2.2 2.2 0 0 1 16 20.2H8A2.2 2.2 0 0 1 5.8 18.4Z", "M8 10.4L10.4 5", "M16 10.4L13.6 5", "M8.8 14.8H15.2"), listOf(Dot(12f, 6f, 1.4f))),
        "fruit" to GlyphSpec(listOf("M12 8.2C8.8 7 5.2 9.4 5.2 13.6C5.2 17.6 8.2 20.6 12 19.8C15.8 20.6 18.8 17.6 18.8 13.6C18.8 9.4 15.2 7 12 8.2Z", "M12 8.2C12 5.8 13.4 4 15.6 3.6"), listOf(Dot(10.2f, 13.8f, 1.4f))),
        "feast" to GlyphSpec(listOf("M4 13.4H20", "M5.4 13.4A6.6 6.4 0 0 1 18.6 13.4", "M3.6 17H20.4", "M9.6 7.4V5.2", "M14.4 7.4V5.2"), listOf(Dot(12f, 5.2f, 1.35f))),
        "bus" to GlyphSpec(listOf("M7.8 4 H16.2 A3 3 0 0 1 19.2 7 V15 A3 3 0 0 1 16.2 18 H7.8 A3 3 0 0 1 4.8 15 V7 A3 3 0 0 1 7.8 4 Z", "M4.8 11.4H19.2", "M8 18V20.2", "M16 18V20.2", "M9.6 7.6H14.4"), listOf(Dot(8.6f, 14.6f, 1.15f))),
        "car" to GlyphSpec(listOf("M3.6 15.4V12.8A1.6 1.6 0 0 1 5.2 11.2H18.8A1.6 1.6 0 0 1 20.4 12.8V15.4A1.6 1.6 0 0 1 18.8 17H17.8", "M13.2 17H10.8", "M6.2 17H5.2A1.6 1.6 0 0 1 3.6 15.4", "M5.8 11.2L8.2 7.2H15.8L18.2 11.2", "M6.5 17 A1.9 1.9 0 1 0 10.3 17 A1.9 1.9 0 1 0 6.5 17 Z", "M13.7 17 A1.9 1.9 0 1 0 17.5 17 A1.9 1.9 0 1 0 13.7 17 Z"), listOf(Dot(12f, 4.4f, 1.35f))),
        "fuel" to GlyphSpec(listOf("M6.6 4.4 H12.2 A2 2 0 0 1 14.2 6.4 V17.6 A2 2 0 0 1 12.2 19.6 H6.6 A2 2 0 0 1 4.6 17.6 V6.4 A2 2 0 0 1 6.6 4.4 Z", "M7.2 8.2H11.6", "M14.2 8.8H16.8A2 2 0 0 1 18.8 10.8V16.2A1.8 1.8 0 0 1 17 18A1.8 1.8 0 0 1 15.2 16.2V13.8", "M3.4 19.6H15.4"), listOf(Dot(9.4f, 14.4f, 1.35f))),
        "plane" to GlyphSpec(listOf("M19.8 4.4C20.3 4.9 20.3 5.7 19.8 6.2L16.4 9.6L18 17.6L16.2 19.4L13.2 13L10 16.2L10.5 18.8L9 20.2L7.3 17L4.1 15.3L5.5 13.8L8.1 14.3L11.3 11.1L4.9 8.1L6.7 6.3L14.7 7.9L18.1 4.4C18.6 3.9 19.3 3.9 19.8 4.4Z"), listOf(Dot(5.8f, 5f, 1.25f))),
        "daily" to GlyphSpec(listOf("M10 8.2 H14 A2.8 2.8 0 0 1 16.8 11 V17.4 A2.8 2.8 0 0 1 14 20.2 H10 A2.8 2.8 0 0 1 7.2 17.4 V11 A2.8 2.8 0 0 1 10 8.2 Z", "M9.6 8.2V5.4H14.4V8.2", "M12 5.4V3.4", "M8.8 3.4H15.6", "M7.4 13.2H16.6"), listOf(Dot(12f, 16.4f, 1.3f))),
        "shirt" to GlyphSpec(listOf("M8.8 4.4L5 6.4L3.2 10L6.2 11.4L7.4 9.6V19.6H16.6V9.6L17.8 11.4L20.8 10L19 6.4L15.2 4.4A3.2 3.2 0 0 1 8.8 4.4Z"), listOf(Dot(12f, 11.2f, 1.3f))),
        "smartphone" to GlyphSpec(listOf("M9.2 3 H14.8 A2.6 2.6 0 0 1 17.4 5.6 V18.4 A2.6 2.6 0 0 1 14.8 21 H9.2 A2.6 2.6 0 0 1 6.6 18.4 V5.6 A2.6 2.6 0 0 1 9.2 3 Z", "M10.4 6.2H13.6"), listOf(Dot(12f, 17.6f, 1.25f))),
        "smoke" to GlyphSpec(listOf("M4.4 12.6 H19.6 A1.2 1.2 0 0 1 20.8 13.8 V15.6 A1.2 1.2 0 0 1 19.6 16.8 H4.4 A1.2 1.2 0 0 1 3.2 15.6 V13.8 A1.2 1.2 0 0 1 4.4 12.6 Z", "M8.4 12.6V16.8", "M17.6 12.6V16.8", "M16.2 9.4C16.2 7.6 18 7.6 18 5.6"), listOf(Dot(19.4f, 6.4f, 1.2f))),
        "snack" to GlyphSpec(listOf("M6.4 11.4H17.6L16.4 19.2A1.8 1.8 0 0 1 14.6 20.8H9.4A1.8 1.8 0 0 1 7.6 19.2Z", "M6.4 11.4A3.2 3.2 0 0 1 8.8 6.4A3.4 3.4 0 0 1 15.2 6.4A3.2 3.2 0 0 1 17.6 11.4", "M10.4 14.4L10.8 18", "M13.6 14.4L13.2 18"), listOf(Dot(12f, 3.8f, 1.35f))),
        "rent" to GlyphSpec(listOf("M4.2 13.8 A4 4 0 1 0 12.2 13.8 A4 4 0 1 0 4.2 13.8 Z", "M11.2 10.8L19.8 4.2", "M16.4 6.8L18.4 9", "M14 8.6L15.8 10.6"), listOf(Dot(8.2f, 13.8f, 1.35f))),
        "utilities" to GlyphSpec(listOf("M13.2 3.2L5.6 13.2H11.6L10.4 20.8L18.4 10.8H12.4Z"), listOf(Dot(19.2f, 5.8f, 1.3f))),
        "telecom" to GlyphSpec(listOf("M4.42 10.77 A10.2 10.2 0 0 1 19.58 10.77", "M7.39 13.45 A6.2 6.2 0 0 1 16.61 13.45"), listOf(Dot(12f, 17.6f, 1.85f))),
        "haircut" to GlyphSpec(listOf("M4 17.2 A2.8 2.8 0 1 0 9.6 17.2 A2.8 2.8 0 1 0 4 17.2 Z", "M14.4 17.2 A2.8 2.8 0 1 0 20 17.2 A2.8 2.8 0 1 0 14.4 17.2 Z", "M8.8 15L16.4 4.2", "M15.2 15L7.6 4.2"), listOf(Dot(12f, 11.2f, 1.2f))),
        "media" to GlyphSpec(listOf("M6.4 5.4 H17.6 A3 3 0 0 1 20.6 8.4 V15.6 A3 3 0 0 1 17.6 18.6 H6.4 A3 3 0 0 1 3.4 15.6 V8.4 A3 3 0 0 1 6.4 5.4 Z", "M10.2 9.4L15.6 12L10.2 14.6Z"), listOf(Dot(17.6f, 8.6f, 1.15f))),
        "travel" to GlyphSpec(listOf("M7 7.6 H17 A2.4 2.4 0 0 1 19.4 10 V17.4 A2.4 2.4 0 0 1 17 19.8 H7 A2.4 2.4 0 0 1 4.6 17.4 V10 A2.4 2.4 0 0 1 7 7.6 Z", "M9.2 7.6V5.4A1.6 1.6 0 0 1 10.8 3.8H13.2A1.6 1.6 0 0 1 14.8 5.4V7.6", "M8.6 7.8V19.6", "M15.4 7.8V19.6"), listOf(Dot(12f, 13.8f, 1.4f))),
        "sport" to GlyphSpec(listOf("M7.4 12H16.6", "M5.6 7.6 H6 A1.4 1.4 0 0 1 7.4 9 V15 A1.4 1.4 0 0 1 6 16.4 H5.6 A1.4 1.4 0 0 1 4.2 15 V9 A1.4 1.4 0 0 1 5.6 7.6 Z", "M18 7.6 H18.4 A1.4 1.4 0 0 1 19.8 9 V15 A1.4 1.4 0 0 1 18.4 16.4 H18 A1.4 1.4 0 0 1 16.6 15 V9 A1.4 1.4 0 0 1 18 7.6 Z", "M2.6 9.8V14.2", "M21.4 9.8V14.2"), listOf(Dot(12f, 12f, 1.45f))),
        "esports" to GlyphSpec(listOf("M6.8 6.8H17.2L20.4 16.6A2.6 2.6 0 0 1 16 19.2L14 17H10L8 19.2A2.6 2.6 0 0 1 3.6 16.6Z", "M7.4 11.8H10.6", "M9 10.2V13.4"), listOf(Dot(15.8f, 11.6f, 1.45f))),
        "medicine" to GlyphSpec(listOf("M5.4 18.6A4.2 4.2 0 0 1 5.4 12.6L12.6 5.4A4.2 4.2 0 0 1 18.6 11.4L11.4 18.6A4.2 4.2 0 0 1 5.4 18.6Z", "M9.2 8.8L15.2 14.8"), listOf(Dot(14.6f, 8.6f, 1.2f))),
        "insurance" to GlyphSpec(listOf("M12 3.2L19.6 6.2V12.2C19.6 16.4 16.4 19.6 12 21C7.6 19.6 4.4 16.4 4.4 12.2V6.2Z", "M8.4 12.2L10.8 14.6L15.8 9.6"), listOf(Dot(12f, 7.6f, 1.1f))),
        "course" to GlyphSpec(listOf("M3 9.2L12 4.6L21 9.2L12 13.8Z", "M6.6 11.2V16.6C8.4 18.2 15.6 18.2 17.4 16.6V11.2", "M20.4 9.6V15.4"), listOf(Dot(20.4f, 16.8f, 1.2f))),
        "software" to GlyphSpec(listOf("M6.2 4.6 H17.8 A2.8 2.8 0 0 1 20.6 7.4 V16.6 A2.8 2.8 0 0 1 17.8 19.4 H6.2 A2.8 2.8 0 0 1 3.4 16.6 V7.4 A2.8 2.8 0 0 1 6.2 4.6 Z", "M3.6 8.8H20.4", "M8.8 12.2L11 14.4L8.8 16.6", "M12.6 16.4H15.8"), listOf(Dot(6.6f, 6.7f, 1f))),
        "red-packet" to GlyphSpec(listOf("M7.6 3.2 H16.4 A2.4 2.4 0 0 1 18.8 5.6 V18.4 A2.4 2.4 0 0 1 16.4 20.8 H7.6 A2.4 2.4 0 0 1 5.2 18.4 V5.6 A2.4 2.4 0 0 1 7.6 3.2 Z", "M5.4 7.8Q12 12.6 18.6 7.8"), listOf(Dot(12f, 11.8f, 1.9f))),
        "treat" to GlyphSpec(listOf("M7.4 10.6C7.4 14 9.4 16.4 12 16.4C14.6 16.4 16.6 14 16.6 10.6L15.4 4.2H8.6Z", "M12 16.4V20.4", "M8.6 20.4H15.4"), listOf(Dot(12f, 11.2f, 1.35f))),
        "salary" to GlyphSpec(listOf("M5.4 6.4 H18.6 A2.2 2.2 0 0 1 20.8 8.6 V15.4 A2.2 2.2 0 0 1 18.6 17.6 H5.4 A2.2 2.2 0 0 1 3.2 15.4 V8.6 A2.2 2.2 0 0 1 5.4 6.4 Z", "M9.2 12 A2.8 2.8 0 1 0 14.8 12 A2.8 2.8 0 1 0 9.2 12 Z"), listOf(Dot(12f, 12f, 1.2f))),
        "bonus" to GlyphSpec(listOf("M12 3.2L14.6 8.6L20.6 9.4L16.2 13.6L17.4 19.6L12 16.6L6.6 19.6L7.8 13.6L3.4 9.4L9.4 8.6Z"), listOf(Dot(12f, 12f, 1.55f))),
        "freelance" to GlyphSpec(listOf("M5.6 5 H18.4 A2.2 2.2 0 0 1 20.6 7.2 V14.2 A2.2 2.2 0 0 1 18.4 16.4 H5.6 A2.2 2.2 0 0 1 3.4 14.2 V7.2 A2.2 2.2 0 0 1 5.6 5 Z", "M2.6 19.4H21.4", "M9.6 16.4L8.8 19.4", "M14.4 16.4L15.2 19.4"), listOf(Dot(12f, 10.8f, 1.5f))),
        "creator" to GlyphSpec(listOf("M16.2 3.8L20.2 7.8L8.8 19.2H4.8V15.2Z", "M13.6 6.4L17.6 10.4"), listOf(Dot(19.2f, 19.2f, 1.4f))),
        "dividend" to GlyphSpec(listOf("M7.6 4.4V19.6", "M6.4 8.2 H8.8 A1 1 0 0 1 9.8 9.2 V14 A1 1 0 0 1 8.8 15 H6.4 A1 1 0 0 1 5.4 14 V9.2 A1 1 0 0 1 6.4 8.2 Z", "M16.4 4.4V19.6", "M15.2 10.4 H17.6 A1 1 0 0 1 18.6 11.4 V14.8 A1 1 0 0 1 17.6 15.8 H15.2 A1 1 0 0 1 14.2 14.8 V11.4 A1 1 0 0 1 15.2 10.4 Z"), listOf(Dot(16.4f, 4.8f, 1.45f))),
        "fund-yield" to GlyphSpec(listOf("M4.4 12.2 A7.6 7.6 0 1 0 19.6 12.2 A7.6 7.6 0 1 0 4.4 12.2 Z", "M12 4.6V12.2H19.6"), listOf(Dot(15.6f, 8.4f, 1.45f))),
        "interest" to GlyphSpec(listOf("M6.8 17.4L17.2 6.8", "M5.4 7.8 A2.4 2.4 0 1 0 10.2 7.8 A2.4 2.4 0 1 0 5.4 7.8 Z", "M13.8 16.2 A2.4 2.4 0 1 0 18.6 16.2 A2.4 2.4 0 1 0 13.8 16.2 Z"), listOf(Dot(12f, 12f, 1.35f))),
        "refund" to GlyphSpec(listOf("M5.59 8.3 A7.4 7.4 0 1 1 6.33 16.76", "M4.6 6.6V11.2H9.2"), listOf(Dot(12f, 12f, 1.65f))),
        "paw" to GlyphSpec(listOf("M12 11.4C9.4 11.4 7.4 13.4 7.4 15.6C7.4 17.1 8.5 18 9.9 18C10.8 18 11.3 17.6 12 17.6C12.7 17.6 13.2 18 14.1 18C15.5 18 16.6 17.1 16.6 15.6C16.6 13.4 14.6 11.4 12 11.4Z", "M5.1 9.6 A1.5 1.5 0 1 0 8.1 9.6 A1.5 1.5 0 1 0 5.1 9.6 Z", "M8.7 6.6 A1.5 1.5 0 1 0 11.7 6.6 A1.5 1.5 0 1 0 8.7 6.6 Z", "M12.5 6.8 A1.5 1.5 0 1 0 15.5 6.8 A1.5 1.5 0 1 0 12.5 6.8 Z"), listOf(Dot(17.4f, 10f, 1.55f))),
    )

    val accountGlyphs: Map<String, GlyphSpec> = mapOf(
        "alipay" to GlyphSpec(listOf("M7.6 3.4 H16.4 A4.2 4.2 0 0 1 20.6 7.6 V16.4 A4.2 4.2 0 0 1 16.4 20.6 H7.6 A4.2 4.2 0 0 1 3.4 16.4 V7.6 A4.2 4.2 0 0 1 7.6 3.4 Z", "M12 6.8V9.8", "M7.6 9.8H16.4", "M14.8 9.8C14 13.8 11.8 16.2 7.6 17.2", "M9 12.8C10.8 14.6 13.4 16.2 16.8 17.2"), listOf(Dot(17.2f, 6.8f, 1.1f))),
        "wechat" to GlyphSpec(listOf("M5.46 13.07 A5.4 5.4 0 1 1 14.67 11.45", "M5.4 13.2L4.2 16.6L7.6 14.8", "M15.4 10C18.2 10 20.4 11.9 20.4 14.2C20.4 15.6 19.6 16.8 18.4 17.5L19.2 19.8L16.6 18.4C13.8 18.9 10.6 17.1 10.6 14.2C10.6 11.9 12.6 10 15.4 10Z"), listOf(Dot(13.8f, 14f, 1.15f))),
        "bank" to GlyphSpec(listOf("M3.4 9.6L12 4L20.6 9.6Z", "M6.4 9.6V17.4", "M12 9.6V17.4", "M17.6 9.6V17.4", "M3.8 20H20.2"), listOf(Dot(12f, 7.3f, 1.05f))),
        "cash" to GlyphSpec(listOf("M5.4 6.4 H18.6 A2.2 2.2 0 0 1 20.8 8.6 V15.4 A2.2 2.2 0 0 1 18.6 17.6 H5.4 A2.2 2.2 0 0 1 3.2 15.4 V8.6 A2.2 2.2 0 0 1 5.4 6.4 Z", "M9.4 12 A2.6 2.6 0 1 0 14.6 12 A2.6 2.6 0 1 0 9.4 12 Z"), listOf(Dot(12f, 12f, 1.15f))),
        "brokerage_cash" to GlyphSpec(listOf("M6.4 3.8 H17.6 A3.2 3.2 0 0 1 20.8 7 V17 A3.2 3.2 0 0 1 17.6 20.2 H6.4 A3.2 3.2 0 0 1 3.2 17 V7 A3.2 3.2 0 0 1 6.4 3.8 Z", "M8.6 6.8V17.2", "M15.4 6.8V17.2", "M7 9.8H10.2V13.8H7Z", "M13.8 8.4H17V12.8H13.8Z"), listOf(Dot(15.4f, 16.8f, 1.15f))),
        "exchange_cash" to GlyphSpec(listOf("M12 3.2L20.6 12L12 20.8L3.4 12Z", "M12 8.2L15.8 12L12 15.8L8.2 12Z"), listOf(Dot(12f, 12f, 1.45f))),
        "credit_card" to GlyphSpec(listOf("M5.6 5.8 H18.4 A2.6 2.6 0 0 1 21 8.4 V15.6 A2.6 2.6 0 0 1 18.4 18.2 H5.6 A2.6 2.6 0 0 1 3 15.6 V8.4 A2.6 2.6 0 0 1 5.6 5.8 Z", "M3.2 10.2H20.8", "M6.6 14.4H10.8"), listOf(Dot(16.6f, 14.4f, 1.35f))),
        "wallet" to GlyphSpec(listOf("M4.6 7.2V5.6A1.6 1.6 0 0 1 6.2 4H17A1.6 1.6 0 0 1 18.6 5.6V7.2", "M6.2 7.2 H17.8 A2.8 2.8 0 0 1 20.6 10 V17 A2.8 2.8 0 0 1 17.8 19.8 H6.2 A2.8 2.8 0 0 1 3.4 17 V10 A2.8 2.8 0 0 1 6.2 7.2 Z", "M15 11.8H20.6V15.2H15A1.7 1.7 0 0 1 15 11.8Z"), listOf(Dot(16.2f, 13.5f, 1.05f))),
    )

    private val parentGenericKeys = setOf("fork-spoon","subway","shopping","home","game-ps","hospital","book-open","gift","wallet","briefcase","chart-line","coins")

    /** 优先根据细分类名识别专属二级图标键，避免旧父级泛化键覆盖细分图标。 */
    fun resolveCategoryIconKey(iconKey: String?, name: String, txType: String = "expense"): String {
        val raw = (iconKey ?: "").trim().lowercase()
        val inferred = matchName(name.trim())
        if (inferred != null && (raw.isEmpty() || (raw != inferred && raw in parentGenericKeys))) return inferred
        if (raw in categoryGlyphs) return raw
        return inferred ?: if (txType == "income") "coins" else "coins"
    }

    private fun matchName(n: String): String? = when {
        n.contains("早餐") -> "breakfast"
        n.contains("正餐") -> "dining"
        n.contains("吃饭") -> "dining"
        n.contains("咖啡") -> "coffee"
        n.contains("奶茶") -> "coffee"
        n.contains("饮品") -> "coffee"
        n.contains("买菜") -> "groceries"
        n.contains("生鲜") -> "groceries"
        n.contains("水果") -> "fruit"
        n.contains("聚餐") -> "feast"
        n.contains("公交") -> "bus"
        n.contains("地铁") -> "bus"
        n.contains("打车") -> "car"
        n.contains("滴滴") -> "car"
        n.contains("加油") -> "fuel"
        n.contains("停车") -> "fuel"
        n.contains("机票") -> "plane"
        n.contains("火车") -> "plane"
        n.contains("日用") -> "daily"
        n.contains("百货") -> "daily"
        n.contains("服饰") -> "shirt"
        n.contains("鞋包") -> "shirt"
        n.contains("数码") -> "smartphone"
        n.contains("家电") -> "smartphone"
        n.contains("烟") -> "smoke"
        n.contains("零食") -> "snack"
        n.contains("房租") -> "rent"
        n.contains("房贷") -> "rent"
        n.contains("水电") -> "utilities"
        n.contains("燃气") -> "utilities"
        n.contains("宽带") -> "telecom"
        n.contains("话费") -> "telecom"
        n.contains("通讯") -> "telecom"
        n.contains("理发") -> "haircut"
        n.contains("影音") -> "media"
        n.contains("会员") -> "media"
        n.contains("旅游") -> "travel"
        n.contains("度假") -> "travel"
        n.contains("聚会") -> "sport"
        n.contains("运动") -> "sport"
        n.contains("健身") -> "sport"
        n.contains("游戏") -> "esports"
        n.contains("门诊") -> "medicine"
        n.contains("药品") -> "medicine"
        n.contains("体检") -> "insurance"
        n.contains("保险") -> "insurance"
        n.contains("书籍") -> "course"
        n.contains("课程") -> "course"
        n.contains("软件") -> "software"
        n.contains("订阅") -> "software"
        n.contains("红包") -> "red-packet"
        n.contains("礼金") -> "red-packet"
        n.contains("请客") -> "treat"
        n.contains("送礼") -> "treat"
        n.contains("基本工资") -> "salary"
        n.contains("绩效") -> "bonus"
        n.contains("奖金") -> "bonus"
        n.contains("外包") -> "freelance"
        n.contains("咨询") -> "freelance"
        n.contains("内容") -> "creator"
        n.contains("创作") -> "creator"
        n.contains("分红") -> "dividend"
        n.contains("派息") -> "fund-yield"
        n.contains("利息") -> "interest"
        n.contains("报销") -> "refund"
        n.contains("退款") -> "refund"
        n.contains("宠物") -> "paw"
        else -> null
    }
}
