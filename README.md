# NutsGo

**牌桌决策 · 多人结算 · 战绩统计**

NutsGo 是一款面向德州扑克玩家的纯本地 iOS 效率工具，使用 SwiftUI + SwiftData 原生打造。无需注册账号、无广告、数据完全保存在本机，覆盖线下对局从牌桌辅助、多人记分结算到个人长期复盘的完整流程。

---

## 核心功能

### 1. 首页与牌桌实用工具

首页提供「开始记分」快捷入口以及 4 款离线牌桌工具：

- **胜率计算（Hold'em Equity）**：内置基于位运算与预计算查表的高速 7 张牌牌型评估器，支持两人手牌在任意阶段（翻前 / 翻牌 / 转牌 / 河牌）的胜率、平局率与 Equity 计算；2–5 张公共牌采用精确枚举，0–1 张公共牌采用高速蒙特卡洛模拟。
- **Call / Fold**：支持在 5%–95% 之间设定跟注频率，通过 1–100 随机掷点辅助执行混合策略决策。
- **倒计时**：支持「行动计时（Shot Clock）」与「回合倒计时（Round Timer）」双模式，内置多档常用时长预设、一键延时（`+30s` / `+5m`）及分级倒计时提醒。
- **概率速算**：基于精确组合数学计算，内置「经典对决」「成牌概率」「听牌补牌（Outs 与二四法则对比）」「底池赔率（Pot Odds 与最低所需 Outs）」四大速查与计算模块。

### 2. 多人对局记分与结算

- **实时记分**：快速创建多人对局，支持自定义每手买入额、对局计时，并自动联想历史地点与历史牌友名单。
- **自动对账与按比例配平**：实时汇总全桌总买入、总带出与分差状态；当出现账目缺口或盈余时，采用**最大余额法（Largest Remainder Method）**按盈利/亏损比例分配整数配平额，确保最终全桌净和严格为 0。
- **最简转账方案**：自动计算最少笔数的「谁转给谁多少」结算路径。
- **战报分享与战绩同步**：支持一键复制文字结算单、渲染高清结算长图并保存至相册，同时可将「我」的本场成绩一键同步至个人战绩库。

### 3. 个人战绩与多维统计

- **战绩管理**：在「战绩」页通过分段切换管理「个人战绩」与「多人对局」，支持排序、单条编辑、批量多选删除，并可自动关联同场多人结算单。
- **统计分析**：支持按时间范围（全部 / 近 3 个月 / 近 6 个月 / 今年）筛选，提供：
  - 累计净分、总场次、总时长、时薪、场均盈亏、胜率等核心指标
  - 盈亏比、最大单场盈亏、最长连胜、当前连胜/连败状态与最大回撤（Max Drawdown）
  - 累计收益曲线图、月度盈亏柱状图、月度明细汇总表与按地点拆解统计

### 4. 安全隐私与数据管理

- **纯本地存储**：采用 SwiftData 持久化，并对多人结算单额外维护本地 JSON 磁盘快照；已声明隐私清单（`PrivacyInfo.xcprivacy`），不收集、不上传任何个人数据。
- **隐私密码保护**：支持开启 4 位隐私密码（加盐 SHA-256 哈希存于系统 Keychain）及 Face ID / Touch ID 快速解锁，保护「战绩」与「统计」页面；退至后台或切换多任务时自动覆写独立 `UIWindow` 隐私遮蔽层防止内容泄露。
- **全量备份与恢复**：支持一键导出包含个人档案、全部个人战绩与多人对局的 JSON 备份文件，并支持「合并导入（保留现有数据）」与「覆盖恢复」两种恢复方式，方便防丢与换机迁移。
- **个性化偏好与支持**：支持深色（默认）/ 浅色 / 跟随系统外观模式，支持「红涨绿跌 / 绿涨红跌」积分配色切换；内置基于 StoreKit 2 的自愿打赏入口。

---

## 技术栈与环境要求

- **平台与系统**：iOS 17.0+（iPhone 竖屏）
- **开发语言与框架**：Swift 5、SwiftUI、SwiftData、Swift Charts、Observation
- **系统能力**：`CryptoKit`、`Security`（Keychain）、`LocalAuthentication`（Face ID / Touch ID）、`StoreKit`（StoreKit 2）、`Photos`
- **依赖管理**：零第三方依赖，纯原生 Apple Frameworks

---

## 目录结构

```text
NutsGo/
├── NutsGoApp.swift                 # 应用入口、SwiftData 容器与生命周期管理
├── ContentView.swift               # 底部导航架构与隐私锁状态分发
├── Models/                         # SwiftData 模型、偏好设置、统计与结算数据结构
├── Services/                       # 核心业务与纯计算引擎
│   ├── HoldemEquityEngine.swift    # 7 张牌高速评估与胜率计算引擎
│   ├── CallFoldEngine.swift        # Call / Fold 随机决策引擎
│   ├── CountdownTimerEngine.swift  # 行动/回合倒计时逻辑
│   ├── QuickMathEngine.swift       # 组合概率、Outs 与底池赔率计算引擎
│   ├── SettlementEngine.swift      # 多人对账、最大余额法配平与最简转账引擎
│   ├── SettlementDiskStore.swift   # 多人结算单本地 JSON 快照存储
│   ├── SessionAnalyticsEngine.swift# 战绩统计、回撤与多维汇总引擎
│   ├── AppLockManager.swift        # Keychain 隐私密码与生物识别管理
│   ├── PrivacyShieldController.swift # 后台多任务独立 UIWindow 隐私遮蔽
│   ├── AppBackupService.swift      # 全量 JSON 备份导出、合并与覆盖恢复
│   └── TipJarStore.swift           # StoreKit 2 打赏交易与幂等账本
├── Views/
│   ├── Home/                       # 首页入口与品牌横幅
│   ├── Tools/                      # 胜率计算、Call/Fold、倒计时、概率速算视图
│   ├── Records/                    # 战绩中心（个人战绩 / 多人对局分段切换）
│   ├── History/                    # 个人战绩列表与详情
│   ├── Editor/                     # 个人战绩新增与编辑表单
│   ├── Settlement/                 # 多人记分结算、配平预览与分享长图
│   ├── Analytics/                  # 收益曲线、月度图表与地点拆解
│   ├── Profile/                    # 个人档案、安全隐私、偏好设置、数据管理与打赏
│   └── Components/                 # 通用导航栏、指标卡片、密码键盘与日期选择器
├── Theme/                          # 主题配色与触觉反馈封装
├── Assets.xcassets/                # AppIcon、AppLogo 与主题色
└── PrivacyInfo.xcprivacy           # Apple 隐私清单

Tests/                              # 核心纯逻辑引擎单元测试脚本
├── EquityEngineTests.swift
├── CallFoldTests.swift
├── CountdownTimerTests.swift
├── QuickMathTests.swift
├── SettlementTests.swift
├── AnalyticsLogicTests.swift
├── BackupServiceTests.swift
├── AppLockTests.swift
└── TipJarTests.swift
```

---

## 本地运行

1. 使用 Xcode 打开 `NutsGo.xcodeproj`。
2. 选择 `NutsGo` Scheme 及任意 iOS 17.0+ 模拟器或真机。
3. 在 `Signing & Capabilities` 中替换为你的 Apple Developer Team 即可编译运行（Debug 模式下数据库为空时会自动注入示例数据以便预览）。
4. 如需在模拟器测试打赏流程，可在 Scheme 的 Run → Options 中配置 `NutsGoTipJar.storekit` 本地测试文件。

---

## 联系与反馈

如有问题或功能建议，欢迎联系：[cybinsh@126.com](mailto:cybinsh@126.com)
