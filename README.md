<div align="center">
  <img width="160" height="160" src="assets/images/logo/logo.png" alt="PiliPlus Logo" />
  <h1>A-better-Bilibili-client</h1>
  <p>基于 <a href="https://github.com/bggRGjQaUbCoE/PiliPlus">PiliPlus</a> 二次定制的 Flutter 第三方 BiliBili 客户端</p>

  <p>
    <a href="https://github.com/z12588c/A-better-Bilibili-client"><img src="https://img.shields.io/github/repo-size/z12588c/A-better-Bilibili-client" alt="Repo Size" /></a>
    <a href="https://github.com/z12588c/A-better-Bilibili-client/releases"><img src="https://img.shields.io/github/v/release/z12588c/A-better-Bilibili-client?include_prereleases" alt="Release" /></a>
    <a href="https://github.com/z12588c/A-better-Bilibili-client/blob/main/LICENSE"><img src="https://img.shields.io/github/license/z12588c/A-better-Bilibili-client" alt="License" /></a>
  </p>
</div>

## 🇨🇳 国内访问与高速下载镜像

- **完整使用教程（安装 / iOS 侧载 / 应用内更新 / 刷视频 / WebDAV / FAQ）**：[点击查看 docs/USAGE.md](docs/USAGE.md)

- **国内镜像下载站（自动测速选最快线路 + 常见问题速查）**：[https://z12588c.github.io/A-better-Bilibili-client/](https://z12588c.github.io/A-better-Bilibili-client/)
- **Release 安装包手动加速**：复制 [Releases](https://github.com/z12588c/A-better-Bilibili-client/releases) 中任意安装包链接，在前面拼接以下任一代理前缀即可高速下载：
  - `https://gh-proxy.com/`
  - `https://github.akams.cn/`
  - `https://ghproxy.net/`

---


## ✨ 本分支定制特性

在保留原版 PiliPlus 全部能力的基础上，本仓库新增并优化了以下功能（均默认无侵入、可在设置中随时切换）：

### 🎬 刷视频（Story Feed）沉浸式流式体验
- **双播放器预热秒切**：采用 2 槽位播放器池提前预加载下一条视频，上下滑动切流更丝滑。
- **原生弹幕叠加**：刷视频界面直接加载 gRPC 原生弹幕，支持开关控制。
- **自定义背景氛围**：支持在「呼吸动态模糊背景」与「纯黑背景」之间自由切换。
- **完整互动与过滤**：支持点赞/投币/收藏/稍后再看、观看历史心跳上报、不感兴趣反馈、一键屏蔽 UP 主，以及横屏右侧 / 竖屏底部自适应**分屏评论区**。

### 🪟 液态玻璃外观 (Liquid Glass)
- 路径：**设置 → 外观设置 → 液态玻璃外观 (Liquid Glass)**（默认关闭，实时生效）。
- 为侧边栏、底部导航栏（含普通底栏与悬浮胶囊底栏）及浮层面板提供实时高斯模糊毛玻璃材质、随主题色生成的弥散光晕画布与镜面高光边框。

### 🍮 果冻模式 (Jelly Mode)
- 路径：**设置 → 外观设置 → 果冻模式 (Jelly Mode)**（默认关闭，实时生效，可与液态玻璃叠加）。
- **全局 Q 弹滚动物理**：所有列表、网格与评论区拥有更柔软的高弹性回弹手感。
- **全局触控挤压回弹与果冻涟漪**：点击屏幕时触发体积守恒的轻微挤压回弹与果冻水波纹，滑动列表时自动让位不干扰滚屏。
- **导航栏独立弹跳 & 弹性转场**：切换 Tab 时导航栏触发弹性形变，卡片/弹窗采用饱满大圆角与胶囊按钮，页面切换自带弹性过冲动画。

### 🌐 双语字幕翻译
- 路径：播放器 **CC 字幕菜单** & **设置 → 播放器设置**。
- 当视频自带中/外双语字幕轨时零延迟本地合并显示；仅有单语字幕时支持通过免费 Google 翻译或自定义 OpenAI 兼容接口实时生成双语字幕。

---

## 📱 适配平台

- [x] Android（手机 / 平板横屏适配）
- [x] Windows (x64)
- [x] Linux / macOS / iOS

---

## 📋 核心基础功能（继承自原版）

- **内容浏览**：推荐流、热门、分区、番剧、直播、动态、专栏、热搜与筛选搜索、游客模式 / 无痕模式。
- **播放器能力**：`media_kit` / `mpv` 内核、硬件解码、Anime4K 实时超分辨率（效率/画质优先）、高能进度条、缩略图预览、SponsorBlock 自动跳过、倍速/手势调节、画中画（PiP）、DLNA 投屏、离线缓存。
- **互动与管理**：多账号切换、点赞/投币/收藏/三连、楼中楼评论与图文笔记、站内私信、稍后再看、黑名单与关键词过滤、WebDAV 设置备份恢复。

---

## 🛠️ 基础问题固定解法（FAQ）

### 1. 安装与登录
- **提示「应用未安装 / 签名冲突」**：卸载原版 PiliPlus 或旧签名版本后重新安装（数据先在设置里做 WebDAV 备份）。
- **Android 不知道下哪个包**：手机/平板统一选 `arm64-v8a`；老旧 32 位设备选 `armeabi-v7a`；模拟器选 `x86_64`。
- **提示「请先登录账号」/ 无法点赞、投币、收藏、稍后再看**：在「我的」页面完成 B 站账号登录（推荐扫码登录）。
- **频繁触发风控（`-352` / `-412` / 推荐流空白）**：切换网络或关闭代理节点，重新登录刷新凭证，避免短时间高频下拉刷新。

### 2. 视频播放与画质
- **黑屏有声 / 绿屏 / 花屏 / 硬解崩溃**：进入 **设置 → 播放器设置**，关闭「硬件解码」或切换硬解模式（如 `auto-safe` / 软解）。
- **最高只能看 480P / 720P**：确认已登录账号；1080P60 / 4K / 杜比需账号具备大会员权限，并在播放器设置中调高默认画质。
- **拖动进度条卡顿或加载慢**：在播放器设置中切换 CDN 节点，或降低默认视频编码优先级（老设备关闭 AV1，优先 HEVC/AVC）。
- **音画不同步 / 偶发无声**：Android 端在播放器设置中切换音频输出（`AudioTrack` / `OpenSL`），或暂停重播一次。

### 3. 刷视频（Story Feed）
- **出门用流量耗流太快**：点右上角设置图标，直接开启 **「省流模式」**（关闭后台预加载、压低缓冲并封顶 720P）。
- **切视频后画面卡住 / 视频流解析失败**：点屏幕中央 **「重试播放」**，或直接上滑切下一条；频繁出现则将「优先画质上限」降到 `1080P` 或 `720P`。
- **误触清屏，按钮全不见了**：点顶部 **「退出清屏」** 胶囊按钮，或在右上角设置中关闭「清屏模式」。
- **误屏蔽了某个 UP 主**：点右侧 **「屏蔽」** → 选择 **「清空已屏蔽的 UP 主」**。
- **收藏想指定收藏夹 / 一键收藏**：未开启全局快速收藏时，点按选文件夹、长按一键收藏默认夹；已开启快速收藏时正好相反。
- **手机端打开分屏评论后怎么关**：再点一次右侧 **「评论」** 图标、点评论区关闭按钮，或按系统返回键。
- **想要单集循环 / 不想播完自动划走**：点顶部 **「自动连播」** 胶囊切换为 **「单集循环」**。

### 4. 外观特效（液态玻璃 & 果冻模式）
- **开启后列表掉帧、发热、老设备卡顿**：进入 **设置 → 外观设置**，先关闭 **「液态玻璃外观 (Liquid Glass)」**；仍卡顿再关闭 **「果冻模式 (Jelly Mode)」**。
- **刷视频背景太晃或偏耗电**：右上角刷视频设置 → 背景样式切换为 **「纯黑背景」**。

### 5. 双语字幕翻译
- **视频没有双语字幕**：确认原视频本身带有至少一条 CC 字幕轨（无 CC 字幕无法触发翻译）。
- **免费 Google 翻译超时或无反应**：国内直连环境请改用自定义 OpenAI 兼容 API（填好 Base URL、API Key 与模型名）。
- **自定义 OpenAI 接口报错**：固定检查三项——`Base URL` 是否包含 `/v1`、Key 是否有余额/权限、模型名是否与服务商完全一致。

### 6. 弹幕与数据同步
- **刷视频看不到弹幕**：点顶部弹幕开关图标开启，或确认全局弹幕屏蔽词未过滤掉正常弹幕。
- **观看历史未同步到 B 站**：确保主账号已登录且未开启无痕模式；切视频或退出页面时会自动上报进度。
- **换设备不想重配设置**：在设置中使用 **WebDAV 备份/恢复** 一键迁移。

---


## 🙏 致谢与声明

- 本项目基于开源项目 [bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus) 进行个人定制开发，遵循原项目开源协议（GPL-3.0）。
- 致敬上游与原作者：[bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus)、[orz12/PiliPalaX](https://github.com/orz12/PiliPalaX)、[guozhigq/pilipala](https://github.com/guozhigq/pilipala)。
- 感谢开源社区组件：[bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect)、[media-kit](https://github.com/media-kit/media-kit)、[dio](https://pub.dev/packages/dio) 等。
- 本项目仅用于个人学习与技术研究，所有接口均来自公开网络请求，不提供任何破解或侵权内容。
