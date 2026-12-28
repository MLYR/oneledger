// 日志控制台分仓元数据与字节格式化工具（从 LogConsoleToolbar 拆出保持单文件 <= 400 行）。

import { Clock, Globe, Layers, Server, Smartphone } from "lucide-react";
import type { LogAppSource } from "@/lib/api/logs";

export function formatBytes(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(2)} MB`;
}

export const LOG_APP_TABS: Array<{
  id: LogAppSource;
  label: string;
  hint: string;
  file?: string;
  icon: typeof Server;
}> = [
  {
    id: "backend",
    label: "请求与 SQL (API)",
    hint: "全部 Web / 移动端发起的 HTTP 请求参数、响应体、逐条 SQL 及服务端异常",
    file: "api.jsonl",
    icon: Server,
  },
  {
    id: "web",
    label: "Web 端现场",
    hint: "浏览器页面路由轨迹、断网/超时、JS 运行时异常、渲染崩溃与 console.error",
    file: "web.jsonl",
    icon: Globe,
  },
  {
    id: "mobile",
    label: "移动端现场",
    hint: "App 启动/切页、自动记账命中与跳过、离线 Outbox 补发、应用内更新、弱网与闪退",
    file: "mobile.jsonl",
    icon: Smartphone,
  },
  {
    id: "scheduler",
    label: "后台任务",
    hint: "行情同步、QDII 估值、币安自动同步、快照封存、每日加密备份与日志清理台账",
    file: "scheduler.jsonl",
    icon: Clock,
  },
  {
    id: "",
    label: "全部合并",
    hint: "跨四端按时间或 #request_id 串联追踪整条链路",
    icon: Layers,
  },
];
