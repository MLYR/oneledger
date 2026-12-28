// Web 应用清单（PWA / 主屏幕图标与亮暗主题色，对齐 OneLedger 品牌色板）。
import type { MetadataRoute } from "next";

export default function manifest(): MetadataRoute.Manifest {
  return {
    name: "OneLedger — 个人全资产记账与投资追踪",
    short_name: "OneLedger",
    description: "统一消费记账、跨市场股票/基金/QDII/加密货币实时估值与每日净资产统计",
    start_url: "/",
    display: "standalone",
    background_color: "#f6efef",
    theme_color: "#090a0d",
    icons: [
      {
        src: "/icons/icon-192.png",
        sizes: "192x192",
        type: "image/png",
      },
      {
        src: "/icons/icon-512.png",
        sizes: "512x512",
        type: "image/png",
      },
      {
        src: "/icons/icon-maskable-512.png",
        sizes: "512x512",
        type: "image/png",
        purpose: "maskable",
      },
    ],
  };
}
