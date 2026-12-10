# android-google-apps

一个面向 AI Agent（Antigravity / Claude Code / Codex / Cursor 等）的 **免 Root、通过 ADB 自动诊断并修复国产安卓手机 Google 服务（GMS）与 GBox 冲突、并自动化安装 Google Play 应用** 的 Skill。

> **An AI Agent Skill for diagnosing and fixing GMS / GBox conflicts and automating Google Play app installation on non-rooted Chinese Android phones via ADB.**

---

## 为什么做这个 Skill？

国产安卓手机（StepOS、HarmonyOS 4.x、HyperOS、ColorOS、OriginOS 等）在安装 Google 应用时，经常会踩到几个非常隐蔽的坑：

1. **手动装了残缺谷歌三件套反手把 GBox 搞崩**：普通用户通过安装包把 `com.google.android.gms` 装进 `/data/app/`，缺少系统特权分区权限 `android.permission.INTERACT_ACROSS_USERS`，不仅原生 Play 商店一启动就崩溃，还会因为包名冲突劫持 GBox 内置的 microG 沙盒，导致 GBox 一起失效。
2. **系统预装了 GMS 但被隐藏禁用**：直接跑 `adb shell pm enable` 会被系统 `SecurityException` 拒绝，必须通过设置 UI 打开厂商的「Google 基础服务」总开关。
3. **国产 ROM 后台冻结**：即便启用了服务，厂商冻结机制（如 `StepOSFreeze`、`CommonInterception`）也会在后台拦截 `GmsClient` 唤醒，导致登录界面无限转圈。
4. **`ping` 误判网络**：很多代理环境屏蔽 ICMP 但放行 HTTPS，`ping www.google.com` 100% 丢包会误导排查方向。

市面上已有的 ADB Skill 只管通用点屏幕，而 GitHub 上的谷歌三件套脚本大多要求 **Root** 推包到 `/system/priv-app`。本 Skill 把整套**免 Root 诊断 → 冲突清理 → 后台放行 → GBox Play 商店自动化装 App** 的实战流程沉淀下来，让 AI Agent 一次跑通。

---

## 核心能力

- **一键环境体检 (`scripts/diagnose_gms.sh`)**
  - 自动读取设备型号、Android 版本、ABI
  - 通过 HTTPS `generate_204` 检测真实 Google 连通性（不依赖 ICMP `ping`）
  - 区分 GMS / GSF / Play 商店是系统预装（`/system/priv-app`）还是用户误装（`/data/app`）
  - 自动抓取 `INTERACT_ACROSS_USERS` 崩溃与厂商后台冻结拦截日志
- **三条自动修复路径**
  - **Path A（冲突修复）**：发现 `/data/app` 残缺三件套与 GBox 冲突时，**先备份 APK 到本地再卸载**，释放 GBox 内置 microG 容器并加入后台白名单。
  - **Path B（原生启用）**：系统预装 GMS 但被禁用时，通过 `uiautomator` 打开系统设置中的「Google 基础服务」开关，并放行 Doze 与厂商后台管控。
  - **Path C（零基础引导）**：无原生 GMS 且未装 GBox 时引导安装 GBox（纯血 HarmonyOS NEXT 自动提示改用卓易通/出境易）。
- **免 Root 自动化安装应用**
  - 自动打开 GBox 里的 Google Play 商店并推进到 Google 登录页（**账号密码严格交由用户在手机上手动输入，绝不经手凭据**）。
  - 登录后自动在 Play 商店搜索并安装用户指定的应用（如 ChatGPT、Telegram、X 等），自动规避中文输入法联想误转、关闭桌面快捷方式弹窗、跳过手机已原生安装的应用（如 Chrome）。

---

## 目录结构

```text
android-google-apps/
├── SKILL.md                  # AI Agent Skill 主指令与完整排错工作流
├── scripts/
│   └── diagnose_gms.sh       # 独立可运行的 ADB 一键体检脚本
└── README.md
```

---

## 快速开始

### 1. 作为 AI Agent Skill 安装

将仓库克隆到你的全局 Skills 目录（不同客户端路径略有差异）：

```bash
# Antigravity / 通用 ~/.agents/skills
git clone https://github.com/gxinxing/android-google-apps-skill.git ~/.agents/skills/android-google-apps

# Claude Code
git clone https://github.com/gxinxing/android-google-apps-skill.git ~/.claude/skills/android-google-apps
```

### 2. 连接手机并开始使用

1. 手机开启 **开发者选项 → USB 调试**，用数据线连接电脑并点「允许调试」。
2. 确保电脑已安装 `adb`（macOS 可通过 `brew install android-platform-tools` 安装）。
3. 直接对 AI Agent 说：
   - “我手机里 GBox 用不了，帮我查一下并修好”
   - “帮我在手机上装一下 ChatGPT、Telegram 和 X”

### 3. 单独运行体检脚本

你也可以不通过 AI，直接在终端运行体检脚本：

```bash
chmod +x scripts/diagnose_gms.sh
bash scripts/diagnose_gms.sh [可选: 设备序列号]
```

---

## 常见问题速查

| 现象 | 常见原因 | 本 Skill 的处理方式 |
| :--- | :--- | :--- |
| `ping google.com` 100% 丢包 | 代理/路由器屏蔽 ICMP | 改用 `curl .../generate_204` 检测 HTTPS `204` |
| `pm enable` 报 `SecurityException` | Shell 无权修改厂商受保护组件状态 | 通过 UI 搜索并开启设置中的「Google 基础服务」 |
| GMS 启动崩溃 `INTERACT_ACROSS_USERS` | 用户手动装在 `/data/app` 缺少特权 | 自动备份 APK 后卸载冲突包，改用 GBox 内置 microG |
| `Process was restricted in background` | 厂商省电/冻结机制拦截后台唤醒 | `deviceidle` + `appops` + 厂商电池「手动管理」放行 |
| `input text` 输入英文变中文 | 手机中文输入法联想拦截 | 优先使用大写/短词并结合 `u.xml` 校验搜索建议 |

---

## 安全与隐私说明

- **绝不收集或代输密码**：流程推进到 Google 账号登录页后自动暂停，由用户在手机屏幕上亲自输入账号密码。
- **卸载前强制备份**：清理冲突的 `/data/app` GMS 包前，自动 `adb pull` 备份到本机目录，随时可恢复。
- **全程免 Root**：不解锁 Bootloader、不修改 `/system` 分区。

## License

MIT
