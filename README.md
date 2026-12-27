# NutsGo

**策略分析 · 牌桌工具 · 记分统计**

NutsGo 是一款面向德州扑克玩家的纯本地 iOS 效率工具，使用 SwiftUI + SwiftData 原生打造。无需注册账号、无广告、数据完全保存在本机，覆盖翻前策略查表、离线牌桌辅助、多人记分结算到个人长期复盘的完整流程，并内置 11 种语言实时本地化。

---

## 核心功能

应用采用「首页 · 策略 · 记录 · 我的」四栏底部导航架构（`ContentView.swift`）：

### 1. 首页与牌桌实用工具（首页）

首页提供交互式品牌横幅、「记录新 Session」快捷入口以及 4 款离线牌桌工具：

- **胜率计算（Hold'em Equity）**：内置基于位运算与预计算查表的高速 7 张牌牌型评估器，支持两人手牌在任意阶段（翻前 / 翻牌 / 转牌 / 河牌）的胜率、平局率与 Equity 计算；2–5 张公共牌采用精确枚举，0–1 张公共牌采用高速蒙特卡洛模拟。
- **Call / Fold**：支持在 5%–95% 之间设定跟注频率，通过 1–100 随机掷点辅助执行混合策略决策。
- **倒计时**：支持「行动计时（Shot Clock）」与「回合倒计时（Round Timer）」双模式，内置多档常用时长预设（15s–90s / 15m–45m）、一键延时（`+30s` / `+5m`）及分级倒计时提醒。
- **概率速算**：基于精确组合数学计算，内置「经典对决」「成牌概率」「听牌补牌（Outs 与二四法则对比）」「底池赔率（Pot Odds 与最低所需 Outs）」四大速查与计算模块。

### 2. 翻前策略范围表（策略）

- **86 套内置基准范围**：基于常规深度 **100x** 均衡基准，完整覆盖 **6人桌（35 套：率先开池 5 / 面对开池 15 / 面对 3-Bet 15）**与 **9人桌（51 套：率先开池 8 / 面对开池 24 / 面对 3-Bet 19）**下的「率先开池（RFI）」「面对开池（Facing Open）」「面对 3-Bet（Facing 3-Bet）」三大高频翻前场景。
- **13×13 交互式起手牌矩阵**：169 格严格映射全部 1,326 种起手牌组合（对角线口袋对 6 组合、右上方同花 4 组合、左下方杂色 12 组合），以双色比例色块直观展示进攻（加分 / 3-Bet / 4-Bet）、跟分与弃牌的纯策略及混合频率。
- **组合统计与手牌洞察**：顶部实时汇总各动作占比与组合数；轻点矩阵中任意手牌即可查看精确动作频率、组合数与针对性策略要点，并附带矩阵读法说明弹窗。

### 3. 记录中心与多维统计（记录）

合并多人对局、个人战绩与统计分析为统一的「记录」Tab：顶部通过「Session / 个人战绩」分段切换（支持空白区域左右滑动切换）管理两类记录，左上角提供「统计」入口直达多维统计页面，支持按月分组、复制历史对局、单条编辑与批量多选删除。

- **多人对局记分与结算（Session）**：
  - 玩家积分列表置顶，快速录入每手买入与带出；对局信息区支持一键「结束对局」计时，并自动联想历史地点（选中后同步带出该地点最近每手积分）与历史牌友名单。
  - 实时汇总全桌总买入、总带出与分差状态；当出现账目缺口或盈余时，采用**最大余额法（Largest Remainder Method）**按盈利/亏损比例分配整数配平额，确保最终全桌净和严格为 0，并自动计算最少笔数的「谁转给谁多少」最简转账方案。
  - 支持一键复制文字结算单、渲染高清结算长图并保存至相册，并在结束对局或结算时自动将「我」的本场成绩同步关联至个人战绩库。
- **个人战绩与多维统计（统计）**：
  - 个人战绩详情自动匹配关联同场多人结算单；进入「统计」页支持按时间范围（全部 / 近3月 / 近6月 / 今年）筛选，提供：
    - 累计净分、总场次、总时长、时均净分/得分、场均净分/积分、胜率（胜/负/平）等核心指标
    - 得失比、单场最高得分/最大失分、胜/负场场均、最长连胜、当前连胜/连负状态与最大回撤（Max Drawdown）
    - 累计净分走势曲线图（支持全部 / 近3月 / 近10场窗口切换）、月度盈亏柱状图、月度明细汇总表与按地点拆解统计

### 4. 个人中心、隐私安全与本地化（我的）

- **纯本地存储与隐私清单**：采用 SwiftData 持久化，并对多人结算单额外维护本地 JSON 磁盘快照；已声明 Apple 隐私清单（`PrivacyInfo.xcprivacy`），不收集、不上传任何个人数据。
- **隐私密码与空数据伪装模式**：支持开启 4 位隐私密码（加盐 SHA-256 哈希存于系统 Keychain，恒定时间比对）及 Face ID / Touch ID / Optic ID 快速解锁，保护「记录」及其内嵌的「统计」视图；锁屏时输入保留伪装密码 `1234` 可进入**空数据隐私模式**（自动切换至独立内存 SwiftData 容器，展示空白数据且不读取、不修改本机真实数据，再次锁定后即清空）；退至后台或切换多任务时自动覆写独立 `UIWindow` 隐私遮蔽层防止内容泄露。
- **11 种语言实时本地化**：基于 String Catalog（`AppStrings.xcstrings`、`InfoPlist.xcstrings`）支持「跟随系统」与应用内即时切换，覆盖 **11 种语言**：简体中文（`zh-Hans`）、繁體中文（`zh-Hant`）、English（`en`）、日本語（`ja`）、한국어（`ko`）、ไทย（`th`）、Tiếng Việt（`vi`）、Español（`es`）、Português (Brasil)（`pt-BR`）、Deutsch（`de`）、Français（`fr`）。
- **全量备份与恢复**：支持一键导出包含个人档案、全部个人战绩与多人对局的版本化 JSON 备份文件，支持「合并导入（保留本机现有数据并按 ID 去重）」与「覆盖恢复」两种恢复方式，并支持一键清除本机全部数据。
- **个性化偏好与打赏支持**：支持深色（默认）/ 浅色 / 跟随系统外观模式，支持「红正绿负 / 绿正红负」积分配色切换（首次启动按地区自动适配默认配色）；内置基于 StoreKit 2 的 4 档消耗型自愿打赏（具备交易校验、幂等去重与退款扣减账本，伪装模式下自动隐藏）。

---

## 技术栈与环境要求

- **平台与系统**：iOS 17.0+（iPhone 竖屏）
- **开发语言与框架**：Swift 5、SwiftUI、SwiftData、Swift Charts、Observation
- **系统能力**：`CryptoKit`、`Security`（Keychain）、`LocalAuthentication`（Face ID / Touch ID）、`StoreKit`（StoreKit 2）、`Photos`、`AudioToolbox`、`String Catalog`（`.xcstrings`）
- **依赖管理**：零第三方依赖，纯原生 Apple Frameworks

---

## 目录结构

```text
NutsGo/
├── NutsGoApp.swift                    # 应用入口、SwiftData 持久化/内存双容器与生命周期管理
├── ContentView.swift                  # 4-Tab 底部导航架构与隐私锁状态分发
├── AppStrings.xcstrings               # 11 种语言应用内文案 String Catalog
├── InfoPlist.xcstrings                # 系统权限提示多语言 String Catalog
├── Models/                            # SwiftData 模型、偏好设置、策略、统计与结算数据结构
│   ├── GameSession.swift
│   ├── GameSettlement.swift
│   ├── AnalyticsModels.swift
│   ├── SettlementModels.swift
│   ├── StrategyModels.swift
│   ├── AppPreferences.swift
│   └── LocalUserProfile.swift
├── Services/                          # 核心业务与纯计算引擎
│   ├── PreflopRangeEngine.swift       # 6人桌/9人桌 100x 86 套翻前范围解析与策略引擎
│   ├── HoldemEquityEngine.swift       # 7 张牌高速评估与胜率计算引擎
│   ├── CallFoldEngine.swift           # Call / Fold 随机决策引擎
│   ├── CountdownTimerEngine.swift     # 行动/回合倒计时逻辑
│   ├── QuickMathEngine.swift          # 组合概率、Outs 与底池赔率计算引擎
│   ├── SettlementEngine.swift         # 多人对账、最大余额法配平与最简转账引擎
│   ├── SettlementCreationHelper.swift # 多人对局创建、历史地点/牌友联想与持久化辅助
│   ├── SettlementDiskStore.swift      # 多人结算单本地 JSON 快照存储
│   ├── SessionAnalyticsEngine.swift   # 战绩统计、回撤与多维汇总引擎
│   ├── AppLocalization.swift          # 11 种语言解析、运行时切换与测试目录加载
│   ├── AppLockManager.swift           # Keychain 隐私密码、生物识别与空数据伪装密码（1234）
│   ├── PrivacyShieldController.swift  # 后台多任务独立 UIWindow 隐私遮蔽
│   ├── AppBackupCodec.swift           # 版本化 JSON 备份编解码与合并去重规划
│   ├── AppBackupService.swift         # 全量 JSON 备份导出、合并与覆盖恢复执行
│   ├── TipJarStore.swift              # StoreKit 2 打赏交易与幂等账本
│   ├── AppBranding.swift              # 品牌名称、标语与版本信息
│   ├── AppFormatters.swift            # 多语言日期、积分、百分比与时长格式化
│   ├── MockSeedData.swift             # Debug 模式下首次启动示例数据注入
│   └── SystemSharePresenter.swift     # 系统分享面板封装
├── Views/
│   ├── Home/                          # 首页品牌横幅、快捷开局与工具入口（HomeView.swift）
│   ├── Tools/                         # 胜率计算、Call/Fold、倒计时、概率速算视图
│   ├── Strategy/                      # 翻前 13×13 策略矩阵与读法说明视图（StrategyView.swift）
│   ├── Records/                       # 记录中心（Session / 个人战绩分段切换与统计入口）
│   ├── Settlement/                    # 多人记分结算、配平预览与分享长图
│   ├── History/                       # 个人战绩列表与详情
│   ├── Editor/                        # 个人战绩新增与编辑表单
│   ├── Analytics/                     # 统计主视图、月度图表、汇总表与地点拆解
│   ├── Overview/                      # 累计净分走势曲线图卡片（CumulativeProfitChartCard.swift）
│   ├── Profile/                       # 个人档案、安全隐私、语言/偏好设置、数据管理与打赏
│   └── Components/                    # 通用导航栏、空状态、指标卡片、密码键盘与日期选择器
├── Theme/                             # 主题配色与触觉反馈封装（AppTheme.swift）
├── Assets.xcassets/                   # AppIcon、AppLogo 与主题色
└── PrivacyInfo.xcprivacy              # Apple 隐私清单

Tests/                                 # 11 个独立 Swift 纯逻辑引擎单元测试脚本
├── StrategyEngineTests.swift          # 矩阵几何、范围表达式解析、86 套范围归一化与单调性
├── LocalizationTests.swift            # 11 种语言解析、String Catalog 完整度、合规词与实时切换
├── EquityEngineTests.swift            # 7 张牌牌型层级、精确枚举与蒙特卡洛胜率
├── CallFoldTests.swift                # Call / Fold 边界阈值与统计分布
├── CountdownTimerTests.swift          # 倒计时格式化、预设、紧急分级与边界裁剪
├── QuickMathTests.swift               # 组合概率、听牌补牌与底池赔率
├── SettlementTests.swift              # 多人对账、最大余额法配平、最简转账与战绩匹配
├── AnalyticsLogicTests.swift          # 时间范围筛选、指标统计、连胜与最大回撤
├── BackupServiceTests.swift           # JSON 备份编解码、版本校验与合并去重
├── AppLockTests.swift                 # 密码加盐哈希、Keychain 生命周期与 1234 伪装模式
└── TipJarTests.swift                  # StoreKit 交易幂等去重、退款扣减与商品 ID 校验

NutsGoTipJar.storekit                  # StoreKit 2 本地模拟打赏商品配置
NutsGo.xcodeproj/                      # Xcode 工程与共享 Scheme 配置
```

---

## 本地运行与测试

### 构建与运行

1. 使用 Xcode 打开 `NutsGo.xcodeproj`。
2. 选择 `NutsGo` Scheme 及任意 iOS 17.0+ 模拟器或真机。
3. **签名配置说明**：工程默认 `Bundle Identifier` 为 `com.chenyibo.nutsgo`、`Development Team` 为原作者团队。使用其他 Apple Developer Team 编译运行（尤其是真机调试）时，请在 `NutsGo` Target 的 **Signing & Capabilities** 中将 **Team** 替换为你的开发者团队，并将 **Bundle Identifier** 修改为唯一标识（例如 `com.<your-domain>.nutsgo`）。
4. 编译运行即可体验（Debug 模式下数据库为空时会自动注入示例数据以便预览，空数据伪装模式下不会注入）。
5. **本地打赏测试**：共享 Scheme `NutsGo.xcscheme` 已默认关联根目录下的 `NutsGoTipJar.storekit` 本地配置文件（可在 Scheme 的 `Run → Options → StoreKit Configuration` 中查看或切换），在模拟器即可直接测试 4 档打赏流程。

### 运行逻辑单元测试

`Tests/` 目录下包含 11 个独立的 `@main` Swift 纯逻辑测试脚本，无需启动模拟器，可在 macOS 终端中于**仓库根目录**直接用 `swiftc -parse-as-library` 编译运行（注意 `LocalizationTests.swift` 会按相对路径读取 `NutsGo/AppStrings.xcstrings` 与 `NutsGo/InfoPlist.xcstrings`）：

```bash
# 示例：运行翻前策略引擎测试
swiftc -parse-as-library \
  Tests/StrategyEngineTests.swift \
  NutsGo/Models/StrategyModels.swift \
  NutsGo/Services/PreflopRangeEngine.swift \
  NutsGo/Services/AppLocalization.swift \
  -o /tmp/StrategyEngineTests && /tmp/StrategyEngineTests

# 示例：运行 11 种语言本地化与合规性测试
swiftc -parse-as-library \
  Tests/LocalizationTests.swift \
  NutsGo/Services/AppLocalization.swift \
  NutsGo/Services/AppBranding.swift \
  NutsGo/Services/AppFormatters.swift \
  NutsGo/Services/CallFoldEngine.swift \
  NutsGo/Services/CountdownTimerEngine.swift \
  NutsGo/Services/PreflopRangeEngine.swift \
  NutsGo/Services/SettlementEngine.swift \
  NutsGo/Models/AnalyticsModels.swift \
  NutsGo/Models/LocalUserProfile.swift \
  NutsGo/Models/SettlementModels.swift \
  NutsGo/Models/StrategyModels.swift \
  -o /tmp/LocalizationTests && /tmp/LocalizationTests
```

一次性运行全部 11 套逻辑测试脚本：

```bash
set -e
run_test() {
  local name="$1"; shift
  swiftc -parse-as-library "$@" -o "/tmp/$name" && "/tmp/$name"
}

run_test StrategyEngineTests  Tests/StrategyEngineTests.swift NutsGo/Models/StrategyModels.swift NutsGo/Services/PreflopRangeEngine.swift NutsGo/Services/AppLocalization.swift
run_test LocalizationTests    Tests/LocalizationTests.swift NutsGo/Services/AppLocalization.swift NutsGo/Services/AppBranding.swift NutsGo/Services/AppFormatters.swift NutsGo/Services/CallFoldEngine.swift NutsGo/Services/CountdownTimerEngine.swift NutsGo/Services/PreflopRangeEngine.swift NutsGo/Services/SettlementEngine.swift NutsGo/Models/AnalyticsModels.swift NutsGo/Models/LocalUserProfile.swift NutsGo/Models/SettlementModels.swift NutsGo/Models/StrategyModels.swift
run_test EquityEngineTests    Tests/EquityEngineTests.swift NutsGo/Services/HoldemEquityEngine.swift
run_test CallFoldTests        Tests/CallFoldTests.swift NutsGo/Services/CallFoldEngine.swift NutsGo/Services/AppLocalization.swift
run_test CountdownTimerTests  Tests/CountdownTimerTests.swift NutsGo/Services/CountdownTimerEngine.swift NutsGo/Services/AppLocalization.swift
run_test QuickMathTests       Tests/QuickMathTests.swift NutsGo/Services/QuickMathEngine.swift NutsGo/Services/AppLocalization.swift
run_test SettlementTests      Tests/SettlementTests.swift NutsGo/Models/AnalyticsModels.swift NutsGo/Models/SettlementModels.swift NutsGo/Services/SettlementEngine.swift NutsGo/Services/SettlementDiskStore.swift NutsGo/Services/AppFormatters.swift NutsGo/Services/AppLocalization.swift
run_test AnalyticsLogicTests  Tests/AnalyticsLogicTests.swift NutsGo/Models/AnalyticsModels.swift NutsGo/Services/SessionAnalyticsEngine.swift NutsGo/Services/AppFormatters.swift NutsGo/Services/AppLocalization.swift
run_test BackupServiceTests   Tests/BackupServiceTests.swift NutsGo/Models/LocalUserProfile.swift NutsGo/Services/AppBackupCodec.swift NutsGo/Services/AppLocalization.swift
run_test AppLockTests         Tests/AppLockTests.swift NutsGo/Services/AppLockManager.swift NutsGo/Services/AppLocalization.swift
run_test TipJarTests          Tests/TipJarTests.swift NutsGo/Services/TipJarStore.swift NutsGo/Services/AppBranding.swift NutsGo/Services/AppLocalization.swift NutsGo/Theme/AppTheme.swift NutsGo/Models/AnalyticsModels.swift
```

---

## 联系与反馈

如有问题或功能建议，欢迎联系：[cybinsh@126.com](mailto:cybinsh@126.com)
