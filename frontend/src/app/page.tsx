// 首页路由入口：直接渲染「总览」仪表盘视图。
import { TodayOverview } from "@/components/dashboard/today-overview";

export default function HomePage() {
  return <TodayOverview />;
}
