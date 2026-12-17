from dataclasses import dataclass
from decimal import Decimal


@dataclass(frozen=True, slots=True)
class QdiiPreset:
    key: str
    label: str
    proxy_symbol: str
    proxy_market: str  # US_STOCK | HK_STOCK | INDEX | CN_STOCK
    equity_ratio: Decimal
    fx_pair: str
    keywords: tuple[str, ...] = ()


# 常见主流海外指数 / ETF 预设，供前端快捷选择与关键词自动匹配
COMMON_QDII_PRESETS: tuple[QdiiPreset, ...] = (
    QdiiPreset(
        key="nasdaq100",
        label="纳斯达克 100 (QQQ)",
        proxy_symbol="QQQ",
        proxy_market="US_STOCK",
        equity_ratio=Decimal("0.9300"),
        fx_pair="USDCNY",
        keywords=("纳斯达克100", "纳指100", "纳指ETF", "纳斯达克"),
    ),
    QdiiPreset(
        key="nasdaq_tech",
        label="纳斯达克科技 (QTEC / XLK)",
        proxy_symbol="XLK",
        proxy_market="US_STOCK",
        equity_ratio=Decimal("0.9300"),
        fx_pair="USDCNY",
        keywords=("纳指科技", "纳斯达克科技", "标普信息科技", "信息科技"),
    ),
    QdiiPreset(
        key="sp500",
        label="标普 500 (SPY)",
        proxy_symbol="SPY",
        proxy_market="US_STOCK",
        equity_ratio=Decimal("0.9300"),
        fx_pair="USDCNY",
        keywords=("标普500", "标准普尔500", "S&P500"),
    ),
    QdiiPreset(
        key="hstech",
        label="恒生科技 (03033.HK)",
        proxy_symbol="03033",
        proxy_market="HK_STOCK",
        equity_ratio=Decimal("0.9300"),
        fx_pair="HKDCNY",
        keywords=("恒生科技", "HSTECH"),
    ),
    QdiiPreset(
        key="hsi",
        label="恒生指数 (02800.HK)",
        proxy_symbol="02800",
        proxy_market="HK_STOCK",
        equity_ratio=Decimal("0.9300"),
        fx_pair="HKDCNY",
        keywords=("恒生指数", "恒生ETF", "恒生国企"),
    ),
    QdiiPreset(
        key="china_internet",
        label="中概互联 (KWEB)",
        proxy_symbol="KWEB",
        proxy_market="US_STOCK",
        equity_ratio=Decimal("0.9200"),
        fx_pair="USDCNY",
        keywords=("中概互联", "中国互联", "海外中国互联网"),
    ),
    QdiiPreset(
        key="nikkei225",
        label="日经 225 (EWJ)",
        proxy_symbol="EWJ",
        proxy_market="US_STOCK",
        equity_ratio=Decimal("0.9200"),
        fx_pair="JPYCNY",
        keywords=("日经225", "日经ETF", "东证"),
    ),
    QdiiPreset(
        key="soxx",
        label="费城半导体 (SOXX)",
        proxy_symbol="SOXX",
        proxy_market="US_STOCK",
        equity_ratio=Decimal("0.9300"),
        fx_pair="USDCNY",
        keywords=("半导体", "芯片"),
    ),
    QdiiPreset(
        key="dax",
        label="德国 DAX (EWG)",
        proxy_symbol="EWG",
        proxy_market="US_STOCK",
        equity_ratio=Decimal("0.9200"),
        fx_pair="EURCNY",
        keywords=("德国", "DAX"),
    ),
    QdiiPreset(
        key="europe_equity",
        label="欧洲股票 (VGK)",
        proxy_symbol="VGK",
        proxy_market="US_STOCK",
        equity_ratio=Decimal("0.9000"),
        fx_pair="USDCNY",
        keywords=("欧洲", "欧元区", "泛欧"),
    ),
    QdiiPreset(
        key="crude_oil",
        label="国际原油 (USO)",
        proxy_symbol="USO",
        proxy_market="US_STOCK",
        equity_ratio=Decimal("0.9000"),
        fx_pair="USDCNY",
        keywords=("原油", "油气"),
    ),
)

_PRESETS_BY_KEY: dict[str, QdiiPreset] = {p.key: p for p in COMMON_QDII_PRESETS}

# 常见主流场外/场内 QDII 基金代码精确映射表
BUILTIN_QDII_SYMBOL_MAP: dict[str, str] = {
    # 纳斯达克 100
    "270042": "nasdaq100",  # 广发纳斯达克100ETF联接A
    "006479": "nasdaq100",  # 广发纳斯达克100ETF联接C
    "161130": "nasdaq100",  # 易方达纳斯达克100LOF
    "040046": "nasdaq100",  # 华安纳斯达克100ETF联接A
    "014978": "nasdaq100",  # 华安纳斯达克100ETF联接C
    "016055": "nasdaq100",  # 博时纳斯达克100ETF联接A
    "016057": "nasdaq100",  # 博时纳斯达克100ETF联接C
    "019524": "nasdaq100",  # 华夏纳斯达克100ETF联接A
    "015299": "nasdaq100",  # 华夏纳斯达克100ETF联接C
    "513100": "nasdaq100",  # 国泰纳指ETF
    "159941": "nasdaq100",  # 广发纳指ETF
    "513300": "nasdaq100",  # 华夏纳斯达克ETF
    # 纳指科技 / 标普信息科技
    "017091": "nasdaq_tech",  # 景顺长城纳斯达克科技ETF联接A
    "017093": "nasdaq_tech",  # 景顺长城纳斯达克科技ETF联接C
    "159509": "nasdaq_tech",  # 景顺长城纳指科技ETF
    "161128": "nasdaq_tech",  # 易方达标普信息科技LOF
    # 标普 500
    "050025": "sp500",  # 博时标普500ETF联接A
    "006075": "sp500",  # 博时标普500ETF联接C
    "017641": "sp500",  # 摩根标普500指数A
    "019305": "sp500",  # 摩根标普500指数C
    "513500": "sp500",  # 博时标普500ETF
    "159655": "sp500",  # 华夏标普500ETF
    "161125": "sp500",  # 易方达标普500LOF
    # 恒生科技
    "012348": "hstech",  # 天弘恒生科技指数A
    "012349": "hstech",  # 天弘恒生科技指数C
    "013402": "hstech",  # 华夏恒生科技ETF联接A
    "013403": "hstech",  # 华夏恒生科技ETF联接C
    "012804": "hstech",  # 广发恒生科技ETF联接A
    "012805": "hstech",  # 广发恒生科技ETF联接C
    "513180": "hstech",  # 华夏恒生科技ETF
    "513130": "hstech",  # 华泰柏瑞恒生科技ETF
    # 恒生指数
    "000071": "hsi",  # 华夏恒生ETF联接A
    "006381": "hsi",  # 华夏恒生ETF联接C
    "159920": "hsi",  # 华夏恒生ETF
    # 中概互联
    "164906": "china_internet",  # 交银中证海外中国互联网
    "006327": "china_internet",  # 易方达中证海外中国互联网50联接A
    "006328": "china_internet",  # 易方达中证海外中国互联网50联接C
    "513050": "china_internet",  # 易方达中概互联ETF
    # 日经 225
    "513520": "nikkei225",  # 华夏野村日经225ETF
    "513880": "nikkei225",  # 华安三菱日联日经225ETF
    "006810": "nikkei225",  # 摩根日本精选股票
    # 德国 DAX
    "513030": "dax",  # 华安德国(DAX)ETF
    "000614": "dax",  # 华安德国(DAX)联接A
}


def resolve_qdii_preset(symbol: str, name: str | None = None) -> QdiiPreset | None:
    """Resolve built-in QDII preset by exact fund code first, then name keyword fallback."""
    code = symbol.strip().upper().split(".")[0]
    preset_key = BUILTIN_QDII_SYMBOL_MAP.get(code)
    if preset_key is not None:
        return _PRESETS_BY_KEY.get(preset_key)

    if name:
        normalized_name = name.upper().replace(" ", "")
        for preset in COMMON_QDII_PRESETS:
            for kw in preset.keywords:
                if kw.upper().replace(" ", "") in normalized_name:
                    return preset
    return None
