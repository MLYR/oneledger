# OneLedger 移动端（Flutter）开发与调试指南

面向第一次接触 Flutter 的同学：按顺序照抄命令，就能把 Android 模拟器和 Android 真机跑起来并连上本机后端。
产品与视觉规格见 [`docs/MOBILE_SPEC.md`](../docs/MOBILE_SPEC.md)。

---

## 1. 一次性环境准备

在本机（macOS）确认以下工具已装好，缺哪个先补哪个：

```bash
# Flutter（本项目要求 Dart SDK ^3.11，本机已验证 Flutter 3.50.4）
flutter --version

# 检查整体环境（首次会提示部分 Android licenses 未接受）
flutter doctor
flutter doctor --android-licenses   # 一路按 y 接受

# JDK 17（Gradle 编译需要，本机已通过 flutter config 指向 OpenJDK 17）
/usr/libexec/java_home -V
flutter config --list | grep jdk
```

> 本机 `adb` 不在 PATH 里，统一使用绝对路径 `~/Library/Android/sdk/platform-tools/adb`（下文简写为 `adb` 时请自行替换）。
> 其它操作系统请用自己的 Android SDK 路径。

---

## 2. 启动本机后端（必须先做）

移动端登录的是仓库根目录下 Docker Compose 里的 FastAPI。后端镜像为构建模式，**改了后端代码就必须重建**。

```bash
cd /Users/zreo/CODE/OneLedger

# 启动/重建 api（依赖 postgres 会自动拉起）
docker compose up -d --build api

# 确认健康检查返回 {"status":"ok", ...}
curl -s http://127.0.0.1:8000/api/v1/health
```

浏览器打开 `http://127.0.0.1:8000/docs` 可看接口文档；`api` 默认只监听宿主 `127.0.0.1:8000`，所以**外部设备必须走端口转发或反代**（见第 4 节）。

---

## 3. 配置移动端后端地址（一次配置，按目标切换）

移动端登录页没有“服务器地址”输入框，后端地址在**构建期**通过 `--dart-define-from-file` 注入。

`mobile/env.local.json` 已被 `.gitignore` 忽略，不会入库：

```bash
cd /Users/zreo/CODE/OneLedger/mobile
cp env.example.json env.local.json
```

按调试目标编辑 `env.local.json`（注意路径末尾必须带 `/api/v1`）：

| 调试目标 | `API_BASE_URL` | 是否需要端口转发 |
| :--- | :--- | :--- |
| Android 模拟器 | `http://10.0.2.2:8000/api/v1` | 不需要（`10.0.2.2` 就是模拟器眼里的宿主） |
| Android 真机（USB） | `http://127.0.0.1:8000/api/v1` | 需要 `adb reverse`（见第 4 节） |
| 生产/云端 | `https://你的域名/api/v1` | 不需要 |

> 当前工作区里的 `env.local.json` 已配为真机用 `http://127.0.0.1:8000/api/v1`。

装依赖（首次或 `pubspec.yaml` 变更后）：

```bash
flutter pub get
```

---

## 4. 调试 Android 模拟器

```bash
cd /Users/zreo/CODE/OneLedger/mobile

# 启动已有 AVD（本机叫 OneLedger_API36，Android 16 / API 36.1）
flutter emulators --launch OneLedger_API36

# 确认设备在线
flutter devices

# 将 env.local.json 设为 http://10.0.2.2:8000/api/v1 后运行
flutter run -d emulator-5554 --dart-define-from-file=env.local.json
```

模拟器常见维护命令（可选）：

```bash
# 查看本机 AVD
flutter emulators

# 手动冷启动（清空数据重来加 -wipe-data）
~/Library/Android/sdk/emulator/emulator -avd OneLedger_API36 -no-snapshot-save
```

---

## 5. 调试 Android 真机

### 5.1 USB 连接

1. 手机开启「开发者选项 → USB 调试」，插上数据线，弹窗点「允许」。
2. 确认 Mac 能看到设备（记下序列号，例如 `10AFB20F7X0030X`）：

```bash
~/Library/Android/sdk/platform-tools/adb devices -l
```

3. 把宿主机 8000 端口转发给手机（**这一步解决“请求超时”**）：

```bash
~/Library/Android/sdk/platform-tools/adb -s <设备序列号> reverse tcp:8000 tcp:8000
~/Library/Android/sdk/platform-tools/adb -s <设备序列号> reverse --list
```

4. 把 `mobile/env.local.json` 改成 `http://127.0.0.1:8000/api/v1`，然后运行：

```bash
cd /Users/zreo/CODE/OneLedger/mobile
flutter run -d <设备序列号> --dart-define-from-file=env.local.json
```

> 注意：`adb reverse` 在 USB 断开、`adb` 重启或手机重启后会失效，重新执行一次即可。
> 也可以直接构建 APK 装到手机（不依赖热重载）：
> ```bash
> flutter build apk --debug --dart-define-from-file=env.local.json
> ~/Library/Android/sdk/platform-tools/adb -s <设备序列号> install -r build/app/outputs/flutter-apk/app-debug.apk
> ```

### 5.2 无线调试（Android 11+，可选）

```bash
# 手机「开发者选项 → 无线调试 → 使用配对码配对设备」
~/Library/Android/sdk/platform-tools/adb pair <手机IP>:<配对端口>   # 输入手机上显示的 6 位配对码
~/Library/Android/sdk/platform-tools/adb connect <手机IP>:<调试端口>
# 连上之后同样要转发端口
~/Library/Android/sdk/platform-tools/adb -s <手机IP>:<调试端口> reverse tcp:8000 tcp:8000
flutter devices
flutter run -d <手机IP>:<调试端口> --dart-define-from-file=env.local.json
```

---

## 6. 开发期常用命令速查

在 `mobile/` 目录下执行：

| 目的 | 命令 |
| :--- | :--- |
| 装依赖 | `flutter pub get` |
| 静态检查 | `flutter analyze` |
| 跑单元测试 | `flutter test` |
| 格式化代码 | `dart format lib test` |
| 看已连接设备 | `flutter devices` |
| 列出模拟器 | `flutter emulators` |
| 调试运行（带后端地址） | `flutter run -d <设备> --dart-define-from-file=env.local.json` |
| 构建调试包 | `flutter build apk --debug --dart-define-from-file=env.local.json` |
| 构建发布包 | `flutter build apk --release --dart-define-from-file=env.local.json` |
| 清理构建缓存 | `flutter clean && flutter pub get` |
| 看设备日志 | `~/Library/Android/sdk/platform-tools/adb -s <设备> logcat` |

### 6.1 改了代码怎么更新到手机（热部署）

前提：手机通过 USB 连着本机，且 `flutter run -d <设备> --dart-define-from-file=env.local.json` 正在运行（OpenIDEA 里点「运行」即可，调试会话会一直连着手机）。

| 改动类型 | 操作 | 是否需要重装 App |
| :--- | :--- | :--- |
| 普通 Dart 代码（页面、组件、文案、样式） | 保存后触发热重载：终端按 `r`，或用 IDE 的热重载按钮 | 不需要，界面刷新且尽量保留当前页面状态 |
| 改了 `State`/全局变量/初始化逻辑，热重载不生效或状态脏了 | 终端按 `R` 热重启（重新执行 `main()`，清空运行状态） | 不需要 |
| 改 `pubspec.yaml` 依赖、加/换静态资源、改 `--dart-define`（如 `API_BASE_URL`） | 先停掉运行，重新执行 `flutter run ...` 或 `flutter build apk && adb install -r` | 需要 |
| 改 Android 原生代码（`AndroidManifest.xml`、Kotlin、`build.gradle.kts`） | 停掉运行，重新 `flutter run ...`（会重新编译安装） | 需要 |

没有开着 `flutter run` 会话、只想把最新包推到手机时：

```bash
cd /Users/zreo/CODE/OneLedger/mobile
flutter build apk --debug --dart-define-from-file=env.local.json
~/Library/Android/sdk/platform-tools/adb -s <设备序列号> install -r build/app/outputs/flutter-apk/app-debug.apk
```

> `install -r` 覆盖安装会保留登录态/本地数据；改动实在不生效时先 `adb uninstall com.oneledger.oneledger_mobile` 再重装。
> 手机 USB 断开并重连后，`flutter run` 会话会失效，需要重跑命令并补一次 `adb reverse`。

`flutter run` 运行中的交互按键：

- `r` 热重载（保持状态）
- `R` 热重启（重置状态）
- `q` 退出运行
- 终端打印的 DevTools 链接可复制到浏览器查看性能/组件树

`flutter run` 卡住或页面还是旧版本时：先 `q` 停掉，再 `R` 或重新运行；必要时执行 `flutter clean`。

---

## 7. 常见问题排查

| 现象 | 原因 | 解决 |
| :--- | :--- | :--- |
| 真机登录一直转圈/请求超时 | 手机上的包用的是模拟器地址 `10.0.2.2`；或后端只监听 127.0.0.1 | 用 `127.0.0.1` 的 `env.local.json` 重新构建安装，并执行 `adb reverse tcp:8000 tcp:8000` |
| 登录提示「后端未返回移动端刷新令牌」 | 运行的 `api` 容器是旧镜像，不含 `X-Client-Type: mobile` 逻辑 | `docker compose up -d --build api` 后重试 |
| 打开模拟器/手机显示的是旧页面（“自托管服务器地址 / 登录”） | 手机里装有更早的原生 Android 残留包 `com.oneledger.android` | `adb uninstall com.oneledger.android`；当前 Flutter 包名是 `com.oneledger.oneledger_mobile` |
| `adb: command not found` | `platform-tools` 未加入 PATH | 使用 `~/Library/Android/sdk/platform-tools/adb` 全路径 |
| `flutter doctor` 提示 Android licenses 未接受 | 首次使用 Android SDK | `flutter doctor --android-licenses` |
| IDE 点「运行」后真机又超时 | IDE 默认按 `AppConfig.apiBaseUrl` 的默认值构建 | 改用命令行带 `--dart-define-from-file=env.local.json`，或在运行配置里补充该参数 |
| 模拟器系统镜像想更新 | AVD 系统版本落后 | 用 `~/Library/Android/sdk/cmdline-tools/latest/bin/sdkmanager` 安装新 `system-images;...`，再改 `~/.android/avd/<avd>.avd/config.ini` 的 `image.sysdir.1` 与 `target`，用 `-wipe-data` 冷启动 |
| 改动后界面没更新 | 设备里还有旧进程或旧包 | `adb uninstall com.oneledger.oneledger_mobile` 后重新 `flutter run`，或先 `flutter clean` |

> 说明：正式 Release 签名优先读取被 `.gitignore` 忽略的 `mobile/android/key.properties`（对应长期证书存放于 `~/.oneledger/oneledger-release.jks`，**请妥善备份**，覆盖安装要求前后签名一致）；未配置 `key.properties` 时自动回退 debug 签名。

### 6.2 正式发版与「设置 → 应用更新」应用内升级

服务端启用 `./releases:/releases` 挂载后，每次改完移动端执行一条命令即可递增构建号、打包正式签名 APK、计算 `SHA-256` 并写入 `releases/latest.json`（手机端打开「设置 → 应用更新」即可下载并覆盖安装）：

```bash
# 本地 Tailscale 测试发布
./scripts/publish_mobile_release.sh \
  --api-url https://zreomacbook-pro.tail2db290.ts.net:8443/api/v1 \
  --changelog "本次更新说明"

# 后续迁至云服务器后追加 --ssh 自动同步
./scripts/publish_mobile_release.sh \
  --api-url https://你的域名/api/v1 \
  --changelog "本次更新说明" \
  --ssh user@server:/opt/OneLedger/releases
```

---

## 8. 目录速览

```
mobile/
├── lib/
│   ├── main.dart / app.dart        入口、路由与全局主题
│   ├── core/                        配置、网络(Dio)、本地库(Drift)、安全存储
│   ├── features/                    业务页面（auth 登录、shell 外壳、theme_studio 主题工作室）
│   └── ui/                          光学玻璃组件、主题 Token
├── android/                         Android 原生工程（包名 com.oneledger.oneledger_mobile）
├── ios/                             iOS 工程（二期预留，暂不打包）
├── env.example.json                 后端地址配置模板（复制为 env.local.json 使用）
└── pubspec.yaml                     依赖清单
```

更多规格与里程碑见 [`docs/MOBILE_SPEC.md`](../docs/MOBILE_SPEC.md)，进度记录见 [`docs/TASKS.md`](../docs/TASKS.md)。
