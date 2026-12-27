# 琉璃映记 · LumiArk

> 基于 Flutter 3.x 构建的 **Liquid Glass（液态玻璃）** 安卓客户端 —— 融合 **离线优先个人数字档案** 与 **Emby / Bangumi 私人番剧影院**。

**琉璃映记（LumiArk）** 延续 `IRinsho_web` 的个人档案体系（笔记、相册、时间图谱），并内置基于 `media_kit (libmpv)` 的高画质动漫播放器，支持云端 GitHub Actions 自动打包 Release APK 与 App 内自动检测更新。

---

## 核心特性

### 视觉与交互
- **Liquid Glass 液态玻璃 UI**：深色 / 浅色 / 跟随系统三档外观实时切换，设置页、弹窗与合集书架统一适配。
- **弹性滑动 Dock 栏**：`Curves.easeOutBack` 果冻弹性过渡、拖拽横向拉伸形变、镜面边缘高光与活跃指示圆点。
- **流畅度优化**：番剧主界面采用 `IndexedStack` 零延迟切页、视图缓存与 `RepaintBoundary` + `cacheWidth` 图片解码优化。

### 个人档案（离线优先）
- 内置 `assets/archive.json` 离线快照，无网络环境也可完整浏览首页、笔记（Markdown + LaTeX 公式渲染）、相册与时间图谱。
- 支持联网从 `IRinsho_web` 或自定义同步源增量拉取最新内容。

### 番剧影院与首页轮播
- **Emby 媒体库接入**：支持分类横向书架展示（评分角标、真实集数 `RecursiveItemCount`、年份）、续播进度实时上报与下一集预加载。
- **Bangumi 每日新番**：自动同步放送日历与追番记录，内置异常重试与双源（Emby + Bangumi）联合搜索。
- **可定制首页海报轮播**：自由选择来源（混合 / 仅 Emby 片库 / 仅 Bangumi 新番 / 仅 Emby 收藏 / **指定 Emby 媒体库合集**）、展示数量（3–10 张）与自动切换间隔（3–15 秒）。
- **多语言 Logo 匹配**：支持 TMDB API Key，按 `zh-CN > ja > en > Emby` 严格优先级渲染作品艺术字 Logo。
- **自定义 Kazumi JSON 规则导入器**：支持通过链接或粘贴 JSON 导入用户自有播放规则（本仓库不内置任何第三方版权视频站地址）。

### 播放器与画面增强（libmpv）
- **右侧悬浮「画面增强」面板**：
  - **Anime4K 5 档锐利超分**（偏锐化、零涂抹感）：`关闭` / `细节复原 · 快速` / `细节复原 · 高质量` / `强化细节复原 · 快速` / `强化细节复原 · 高质量`。
  - **SDR 转 HDR 4 档逆色调映射**：`关闭` / `低 · 500 nit` / `中 · 750 nit` / `高 · 1000 nit`，联动 `target-peak`、`hdr-compute-peak` 与对比度/饱和度增强。
- **全格式字幕修复**：关闭 Flutter 重复字幕层与副字幕轨，彻底消除黑底方框与 ASS 双层重叠问题；支持内封优先自动选轨、Emby 服务端直链字幕强拉及字号/描边/位置自定义。
- **音频与手势体验**：Android `audiotrack` 稳定输出与倍速防变调、缓冲进度条显示、滑动调进度/亮度/音量、长按 2x 倍速、弹弹Play 弹幕自动匹配。

### 应用内更新
- 启动静默检测 GitHub Releases 最新版本，支持弹窗内直接下载 APK 并调起系统安装（无需跳转浏览器）。

---

## 目录结构

```text
.
├── .github/workflows/build-apk.yml   # GitHub Actions 云端打包与 Release 发布
├── assets/
│   ├── archive.json                  # 离线档案快照
│   └── shaders/                      # Anime4K 锐化与 SDR→HDR GLSL 着色器
│       ├── anime4k_lite.glsl
│       ├── anime4k_hq_clamp.glsl
│       ├── anime4k_hq_restore.glsl
│       ├── anime4k_sharp_restore.glsl
│       └── sdr_to_hdr.glsl
├── lib/
│   ├── data/                         # 档案、Emby、Bangumi、TMDB、弹幕、规则与更新服务
│   ├── pages/                        # 首页、笔记、相册、图谱、番剧、详情与播放器
│   ├── state/app_settings.dart       # 全局设置持久化
│   ├── theme/ir_theme.dart           # 深浅双主题配色与排版
│   └── widgets/                      # Liquid Glass 组件、GlassDock、弹幕与更新弹窗
└── pubspec.yaml
```

---

## 构建与使用

### 1. 同步离线档案数据（可选）
在网页仓库 `E:\IRinsho\IRinsho_web` 中运行：
```powershell
npm run export:archive
```
将生成的 `public\data\archive.json` 复制覆盖本仓库的 `assets\archive.json`。

### 2. 云端自动构建 APK（无需本地 Android Studio）
推送代码至 `main` 分支后，GitHub Actions 会自动补全 `android/` 工程、写入桌面名称 **「琉璃映记」** 并编译 Release APK 发布至 **Releases**。

> **持久化签名提示**：建议在仓库 `Settings → Secrets and variables → Actions` 配置 `ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`，以便后续版本无缝覆盖安装。

---

## 说明
- 当前版本：`v0.4.8+15`
- 隐私与版权：所有服务器地址、API Key（Emby / TMDB / 弹弹Play）均仅保存在用户本地设备并在界面中脱敏显示；本应用不包含、不内置任何受版权保护的第三方影视源地址。
