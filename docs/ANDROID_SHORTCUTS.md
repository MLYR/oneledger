# OneLedger 安卓快捷记账 Webhook 配置指南

> 适用工具：**HTTP Shortcuts**（推荐，免费开源）、**Tasker**、**MacroDroid** 或任意支持 HTTP POST 的自动化客户端。  
> 专用入口：`POST https://<你的域名>/api/v1/transactions/shortcut`

---

## 1. 生成专用 Shortcut Token

1. 登录 OneLedger Web 端，进入 **系统设置 → 快捷记账 Webhook Token**。
2. 点击 **生成 / 重置 Token**，复制形如 `ol_sc_...` 的 Token（仅展示一次，服务端仅存 SHA-256 哈希）。
3. 该 Token **仅具备 `/api/v1/transactions/shortcut` 写入权限**，无法访问登录、系统设置、删除流水或持仓接口。

---

## 2. HTTP Shortcuts 配置（3 秒桌面快捷记账）

### 方案 A：结构化字段直写（零 AI 消耗，最快）

1. 新建 Shortcut → 类型选择 **Regular HTTP Shortcut**。
2. **Basic Request Settings**：
   - Method：`POST`
   - URL：`https://<你的域名>/api/v1/transactions/shortcut`
3. **Request Headers**：
   - `Authorization`: `Bearer ol_sc_你的Token`
   - `Content-Type`: `application/json`
   - `Idempotency-Key`: `{uuid}`（在 Variables 中新建一个 `UUID` 类型变量，防弱网重复入账）
4. **Request Body (Custom Text)**：
   ```json
   {
     "tx_type": "expense",
     "amount": "{amount}",
     "currency": "CNY",
     "account_name": "{account}",
     "category_name": "{category}",
     "note": "{note}"
   }
   ```
   - `amount`：Text Input（Numeric / Decimal）
   - `account`：Multiple Choice（如 `支付宝`, `微信`, `招商银行`）
   - `category`：Multiple Choice（如 `餐饮美食`, `交通出行`, `购物消费`）
   - `note`：Text Input（可选）
5. **Response Handling**：设为 Toast / Dialog 显示返回的 `message`。
6. 长按该 Shortcut 添加到手机桌面或下拉快捷磁贴，点击即可 3 秒入账。

### 方案 B：一句话自然语言记账（`raw_text` 模式，需先在系统设置配置 AI）

- Request Body：
  ```json
  {
    "raw_text": "{input_text}",
    "auto_commit": true
  }
  ```
- 若将 `auto_commit` 设为 `false`（默认），接口仅返回解析后的结构化草稿预览（`mode: "preview"`），不会写入数据库。

---

## 3. Tasker 自动化示例（支付通知触发）

1. **Profile**：`Event → UI → Notification`（监听支付宝 / 微信支付成功通知，需配合 AutoNotification）。
2. **Task**：`Net → HTTP Request`：
   - Method：`POST`
   - URL：`https://<你的域名>/api/v1/transactions/shortcut`
   - Headers：
     ```
     Authorization: Bearer ol_sc_你的Token
     Content-Type: application/json
     Idempotency-Key: %evtprm_id
     ```
   - Body：
     ```json
     {
       "raw_text": "%antitle %antext",
       "auto_commit": false
     }
     ```
   - 建议自动化场景先用 `auto_commit: false` 测试匹配准确度，确认无误后再按需开启。
