<div align="center">
  <img width="160" height="160" src="assets/images/logo/logo.png" alt="PiliPlus Logo" />
  <h1>PiliPlus (Personal Fork)</h1>
  <p>基于 <a href="https://github.com/bggRGjQaUbCoE/PiliPlus">PiliPlus</a> 二次定制的 Flutter 第三方 BiliBili 客户端</p>

  <p>
    <a href="https://github.com/z12588c/c"><img src="https://img.shields.io/github/repo-size/z12588c/c" alt="Repo Size" /></a>
    <a href="https://github.com/z12588c/c/releases"><img src="https://img.shields.io/github/v/release/z12588c/c?include_prereleases" alt="Release" /></a>
    <a href="https://github.com/z12588c/c/blob/main/LICENSE"><img src="https://img.shields.io/github/license/z12588c/c" alt="License" /></a>
  </p>
</div>

## ✨ 本分支定制特性

在保留原版 PiliPlus 全部能力的基础上，本仓库新增并优化了以下功能（均默认无侵入、可在设置中随时切换）：

### 🎬 刷视频（Story Feed）沉浸式流式体验
- **双播放器预热秒切**：采用 2 槽位播放器池提前预加载下一条视频，上下滑动切流更丝滑。
- **原生弹幕叠加**：刷视频界面直接加载 gRPC 原生弹幕，支持开关控制。
- **自定义背景氛围**：支持在「呼吸动态模糊背景」与「纯黑背景」之间自由切换。
- **完整互动与过滤**：支持观看历史心跳上报、不感兴趣反馈、一键屏蔽 UP 主，以及横屏右侧 / 竖屏底部自适应**分屏评论区**。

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

## 🙏 致谢与声明

- 本项目基于开源项目 [bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus) 进行个人定制开发，遵循原项目开源协议（GPL-3.0）。
- 致敬上游与原作者：[bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus)、[orz12/PiliPalaX](https://github.com/orz12/PiliPalaX)、[guozhigq/pilipala](https://github.com/guozhigq/pilipala)。
- 感谢开源社区组件：[bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect)、[media-kit](https://github.com/media-kit/media-kit)、[dio](https://pub.dev/packages/dio) 等。
- 本项目仅用于个人学习与技术研究，所有接口均来自公开网络请求，不提供任何破解或侵权内容。
