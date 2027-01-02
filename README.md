<p align="center">
  <img src="assets/icon/icon.png" width="80" height="80" alt="Hormone 课表图标" />
</p>

<h1 align="center">Hormone 课表</h1>

<p align="center">
  一款简洁、轻量、无广告的 Android 大学课程表应用。<br />
  素纸浅色与墨石深色双主题，离线可用，专注看清每一周的安排。
</p>

<p align="center">
  <a href="https://github.com/Aetik-yue/hormone/actions/workflows/ci.yml"><img src="https://github.com/Aetik-yue/hormone/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
  <a href="https://github.com/Aetik-yue/hormone/releases/latest"><img src="https://img.shields.io/github/v/release/Aetik-yue/hormone" alt="Release" /></a>
  <a href="https://github.com/Aetik-yue/hormone/releases/latest"><img src="https://img.shields.io/badge/Android-7.0%2B-3DDC84?logo=android&logoColor=white" alt="Android 7.0+" /></a>
  <a href="pubspec.yaml"><img src="https://img.shields.io/badge/Flutter-Dart%203.7%2B-02569B?logo=flutter&logoColor=white" alt="Flutter" /></a>
  <a href="#开源许可"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT License" /></a>
</p>

<p align="center">
  <strong><a href="https://github.com/Aetik-yue/hormone/releases/latest">下载最新版</a></strong>
  &nbsp;·&nbsp;
  <strong><a href="version/1.3.1/更新日志.md">v1.3.1 更新日志</a></strong>
  &nbsp;·&nbsp;
  <strong><a href="version">全部版本记录</a></strong>
  &nbsp;·&nbsp;
  <strong><a href="https://github.com/Aetik-yue/hormone/issues">反馈问题</a></strong>
</p>

---

基于 Flutter 与 Material 3 构建，课程与学期全部保存在本地，离线即开即看。当前正式版为 **v1.3.1**，采用「素纸与墨」极简视觉与低饱和莫兰迪矿物色板（兼容历史课程自动调和），仅支持 **Android 7.0（API 24）及以上**。

## 界面预览

| 每周课表（素纸浅色） | 每周课表（墨石深色） | 课程编辑 |
| :---: | :---: | :---: |
| ![每周课表 素纸浅色](docs/screenshots/week.jpg) | ![每周课表 墨石深色](docs/screenshots/week-dark.jpg) | ![课程编辑](docs/screenshots/edit.jpg) |

| 学期管理 | 设置 | 教务导入 |
| :---: | :---: | :---: |
| ![学期管理](docs/screenshots/semester.jpg) | ![设置](docs/screenshots/settings.jpg) | ![教务导入](docs/screenshots/import.jpg) |

## 能做什么

- **清晰查看每周安排**：七天周视图、今日课程时间线、实时当前时间线与进行中课程标识、上午 / 下午 / 晚间时段节律分界；同时段冲突课程自动左右并排展示；支持滑动翻周、周次快速跳转、按课程名 / 教师 / 教室搜索，以及跨午夜自动刷新日期。
- **顺手编辑自己的课表**：轻点课表空白节次即可预览并快捷预填加课，长按悬浮按钮快速切换添加、今日课程与导入；编辑页内置实时卡片预览、星期滑块、6 列周次网格（全选 / 单周 / 双周 / 反选 / 清空）与 10 色莫兰迪矿物色板，支持复制课程、清空可空字段及未保存退出拦截。
- **管理多个学期**：设置开学日期与总周数，自动计算并可视化展示学期进度；切换学期自动定位当前周；支持手动调整当前周并同步首页、日期栏、今日课程与课前提醒，缩短学期时自动收敛越界周次。
- **多方式导入课表**：在内置浏览器中登录教务系统一键抓取，预览勾选并导入；同时支持 `.ics` 日历文件与 `.json` 课程文件，提供替换或合并两种模式并精准标注时间冲突。
- **贴合习惯的外观、作息与提醒**：设置页内置迷你课表缩略图直观切换跟随系统 / 素纸浅色 / 墨石深色；支持课前 5 / 10 / 15 / 30 分钟提醒（Android 重启与覆盖更新后自动恢复排程）；支持自定义 1–16 节作息时间与修改第一节后顺延后续节次。
- **完整备份、桌面小组件与应用内更新**：UTF-8 JSON 一键导出与单事务原子恢复全部学期和课程；提供 Android 桌面“今日课程”小组件；内置更新检查，按设备架构下载较小的 APK，默认经 GHFast 公共中转加速并可一键切换“GitHub 直连”，SHA-256 校验通过后调起系统安装器。

## 下载与开始使用

前往 [GitHub Releases](https://github.com/Aetik-yue/hormone/releases/latest) 下载以 `.apk` 结尾的安装包。`.aab` 用于应用商店分发，不能直接在手机上安装；`.apk.sha256` 为对应的校验文件。

| 安装包 | 适用设备 |
| --- | --- |
| `hormone-vX.Y.Z-android.apk` | 通用包，不确定设备架构时推荐选择 |
| `hormone-vX.Y.Z-arm64-v8a.apk` | ARM 64 位（大多数较新的 Android 手机，体积更小） |
| `hormone-vX.Y.Z-armeabi-v7a.apk` | ARM 32 位设备 |
| `hormone-vX.Y.Z-x86_64.apk` | x86 64 位设备及模拟器 |

1. 安装并打开应用，在**学期管理**中确认开学日期与学期总周数。
2. 点按课表空白格手动加课，或进入**导入**页面从教务系统、`.ics` / `.json` 文件批量导入。
3. 在**设置 → 自定义节次时间**中核对学校作息（默认开启“后续节次同步顺延”：修改第一节开始时间即可将后续已设节次按相同分钟数整体平移，保持课长、课间与午休间隔不变；关闭开关可单独调整第一节，其余节次始终可单独编辑）。
4. 按需开启课前提醒，或在 Android 桌面添加“今日课程”小组件。

日后可在**设置 → 检查更新**中直接升级。应用每天也会静默检查正式版本，更新弹窗支持切换“GitHub 直连”；下载校验完成后交由系统安装页面确认，若中断安装可直接“重试安装”复用本地已校验缓存。

## 课程导入

### 从教务系统抓取

内置目录当前包含 **60 所高校**，支持按校名、拼音、教务系统名称或网址搜索，分为三个适配级别：

| 级别 | 说明 |
| --- | --- |
| 专用适配 | 重庆大学、江西财经大学、沈阳化工大学、南昌大学、井冈山大学具备针对页面结构编写并回归测试的专用解析规则。 |
| 系统兼容 | 按学校使用的教务产品（正方、强智、URP、金智、青果、南软等）复用兼容规则，仍需对应学校账号做实机验证。 |
| 通用抓取 | 使用通用 DOM 课表提取器；学校未在目录中时，也可直接在顶部“通用入口”填写自定义教务系统 URL。 |

学校收录于目录不代表该校所有历史版本教务页面均已实机验证，具体入口与支持级别以应用内展示及 [学校适配器目录](lib/features/import/data/school_adapter.dart) 为准。

抓取流程：**选择学校 → 完成登录 → 打开个人课表 → 点击“抓取课表” → 核对并导入**。

- 验证码、短信验证与统一身份认证需在学校页面手动完成；若教务系统限制校园网访问，请先连接校园网或学校 VPN。
- 登录、浏览与预览阶段保持竖屏；执行抓取时会短暂切换横屏，以保证七天课表列位完整稳定。
- 抓取前请确认课表已加载完毕并展开折叠课程，完整排错步骤可在应用内查看“课程抓取使用说明”。

### 从文件导入

支持 `.ics` 日历文件与 `.json` 课程文件，均作用于**当前激活学期**，执行前会弹窗二次确认：

| 模式 | 对现有课程的影响 |
| --- | --- |
| 替换 | 清空当前学期原有课程，替换为本次勾选的课程。 |
| 合并 | 保留当前学期现有课程，追加导入选中课程并精准标红冲突条目。 |

ICS 导入支持单次与每周重复课程（`RRULE:FREQ=WEEKLY`、`BYDAY`、`INTERVAL`、`COUNT`、`UNTIL`），自动识别 `EXDATE` 停课日期与 `STATUS:CANCELLED` 取消事件，并按自定义作息匹配节次（结束时刻恰好等于下一节开始时不重复多占节次）。

<details>
<summary>展开查看 JSON 课程模板</summary>

保存以下内容为 UTF-8 编码的 `.json` 文件，即可通过“导入课程”批量导入：

```json
{
  "courses": [
    {
      "name": "高等数学",
      "teacher": "陈明远",
      "location": "教一 201",
      "dayOfWeek": 1,
      "startSection": 1,
      "endSection": 2,
      "weeks": [1, 2, 3, 4, 5, 6, 7, 8],
      "color": "#5D7B9D",
      "notes": "记得带教材"
    }
  ]
}
```

- `dayOfWeek`：`1` 表示周一，`7` 表示周日。
- `startSection` / `endSection`：起止节次，范围为 `1–16`，结束节次不能早于开始节次。
- `weeks`：实际上课周次数组，从 `1` 开始，应在当前学期总周数内。
- `teacher`、`location`、`color`、`notes` 均可省略；支持任意十六进制色值，渲染时会自动柔化适配当前明暗主题。
- 顶层也可直接使用课程数组；字段异常的条目会被跳过并在导入页给出提示。

该模板用于向当前学期导入课程；应用导出的多学期完整备份请通过**设置 → 从备份恢复**读取（恢复将替换全部现有学期与课程）。

</details>

## 使用说明与限制

- **按实际上课周展示**：仅在指定周次上课的实验课或选修课需要切换到对应周次查看；导入后未看到课程时请先核对当前学期、周次与节次。
- **ICS 时区处理**：带 `Z` 后缀的 UTC 时间会转换为设备本地时间；非 UTC 的 `TZID` 按学校本地时间解析，跨时区日历导入后建议核对上课时刻。
- **桌面小组件刷新机制**：课表变更、应用回到前台及运行期间跨午夜时触发同步；应用完全处于后台未运行时不会启动独立后台轮询任务。
- **课前提醒与省电策略**：提醒时间基于设置中的节次开始时刻计算；Android 重启与覆盖更新后会自动恢复已排程通知，但厂商省电策略或后台清理仍可能影响准点送达。

## 本地开发

### 环境准备

- Flutter SDK stable（CI 当前固定使用 `3.44.8`），Dart 版本满足 `pubspec.yaml` 中的 `>=3.7.0 <4.0.0`。
- Android SDK 与匹配的 JDK（Gradle 8.14 使用 JDK 21）。
- Node.js：部分学校适配器单元测试会调用 Node 验证 JavaScript 提取脚本。
- Python 3.11+：用于发布清单生成、APK 架构校验、下载测速及相关单元测试。
- Android 真机或模拟器（项目不维护 iOS 构建目标）。

### 首次运行

```bash
git clone https://github.com/Aetik-yue/hormone.git
cd hormone
git switch develop

flutter create . --platforms=android --org com.aetikyue
flutter pub get
dart run build_runner build --delete-conflicting-outputs
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

**运行前请先恢复 Android 原生模板。** `android/` 目录不纳入版本控制，生成的默认工程需要按 [Android 原生整合指南](WIDGET_SETUP.md) 接入 Gradle、Manifest、桌面小组件与应用更新安装配置，随后运行：

```bash
flutter run
```

调试运行无需正式签名；Release 签名配置见 [Android 发布指南](docs/RELEASE.md)。

### 常用命令

```bash
# 修改数据库表或 @DriftDatabase 配置后重新生成代码
dart run build_runner build --delete-conflicting-outputs

# 严格静态分析（CI 门禁）
flutter analyze --fatal-infos --fatal-warnings

# 运行全部 Flutter 测试
flutter test

# 单独运行某个测试文件
flutter test test/week_calculator_test.dart

# 运行发布与校验脚本单元测试
python3 -m unittest discover -s scripts -p "test_*.py"

# 修改图标或启动页资源后重新生成
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

请勿手动编辑 drift 生成的 `lib/data/app_database.g.dart`；路由表直接声明于 `lib/app/router.dart`，修改路由无需重新代码生成。

### 技术栈与目录结构

| 层面 | 实现 |
| --- | --- |
| 界面与动效 | Flutter、Material 3、素纸/墨石主题与克制动效系统 |
| 状态管理 | Riverpod |
| 本地存储 | drift / SQLite（后台 isolate 打开） |
| 路由 | go_router |
| 教务抓取 | webview_flutter、学校适配器目录与 JS 提取脚本 |
| 系统能力 | flutter_local_notifications、home_widget、share_plus |
| 应用更新 | GitHub Releases / GHFast 公共中转 / 自有镜像、HTTP 流式下载、SHA-256 校验、Android 系统安装器 |

```text
lib/
├── app/                 # go_router 路由表
├── core/                # 领域模型、常量、素纸/墨石主题、动效与纯函数工具
├── data/                # drift 数据库、表定义、Repository、Provider 与数据映射
└── features/
    ├── course/          # 课程编辑与快捷预填表单
    ├── import/          # 教务抓取、ICS/JSON 解析与导入预览
    ├── notification/    # 课前提醒设置与通知调度
    ├── schedule/        # 周课表、今日课程时间线、详情与搜索
    ├── semester/        # 多学期管理
    ├── settings/        # 主题外观、作息时间、备份与恢复
    ├── update/          # 版本检查与应用内更新
    └── widget/          # Android 桌面小组件桥接
native_templates/        # Android 原生 Gradle、小组件与更新安装模板
test/                    # 领域逻辑、数据层、适配脚本与界面测试
scripts/                 # 本地签名构建、APK 架构校验、更新清单生成与测速脚本
docs/                    # 界面截图、架构文档与发布指南
version/                 # 各版本更新日志
```

各功能模块按 `application/`、`presentation/` 分层，按需包含 `data/` 与 `domain/`；Repository 仅向上层暴露领域模型，drift 实体通过 `lib/data/mappers.dart` 转换。详细架构说明见 [系统设计文档](docs/system_design.md)。

### 适配新学校

1. 在 `lib/features/import/data/` 中实现 `SchoolAdapter`，提供学校名称、登录地址、课表地址、页面判断逻辑与 `extractJs`。
2. 在 [school_adapter.dart](lib/features/import/data/school_adapter.dart) 中注册适配器并补充无声调拼音键与适配级别；可复用标准教务系统规则的学校可直接使用 `ConfiguredSchoolAdapter`。
3. 提取脚本需返回可由 `ExtractedCourse.fromJson` 解析的 JSON 字符串（包含 `name`、`dayOfWeek`、`startSection`、`endSection`、`weeks` 及可选的 `teacher`、`location`）。
4. 为解析逻辑补充回归测试（覆盖单双周、连续节次、重名课程与空页面），可参考 `test/cqu_adapter_test.dart`、`test/jgsu_adapter_test.dart`。

## 构建与发布

接入原生模板并完成 [正式签名配置](docs/RELEASE.md) 后，可直接构建：

```bash
flutter build apk --release
flutter build appbundle --release
```

使用 `scripts/build_signed_android.ps1` 构建正式版时，通用包、三种分架构 APK、AAB、SHA-256 校验文件与 `latest.json` 会统一输出到 `build/release/`。

仓库以 `develop` 为日常集成分支，`main` 仅保留稳定发布代码；提交信息遵循 `type(scope): description` 规范。推送到 `main` / `develop` 时会自动触发 [CI](.github/workflows/ci.yml) 执行代码生成、严格静态分析、Flutter 测试与发布脚本单测；推送 `v*` 标签或在 `main` 上推送标题为 `chore(release): publish vX.Y.Z` 的提交后，[Release Build](.github/workflows/release.yml) 会自动重建 Android 工程、注入固定签名、校验签名证书与架构并发布 GitHub Release。

详细签名与发布步骤见 [Android 发布指南](docs/RELEASE.md)，更新源与镜像配置见 [更新加速接入说明](UPDATE_SETUP.md)。

## 反馈与参与

欢迎通过 [Issues](https://github.com/Aetik-yue/hormone/issues) 反馈 Bug、提出功能建议或贡献学校适配规则。

提交问题时请尽量附上应用版本、Android 版本、复现步骤与截图；教务导入相关问题可补充学校名称、教务系统类型及脱敏后的页面结构，**切勿提交账号密码、验证码、Cookie 或含个人信息的网页源码**。

## 开源许可

本项目基于 MIT License 开源。

感谢提供反馈、参与测试和贡献代码的朋友。
