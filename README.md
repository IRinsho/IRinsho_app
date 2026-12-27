# IRinsho App (Flutter)

`IRinsho_web` 的原生安卓客户端，纯黑 + 靛紫视觉主题，离线优先，支持通过 GitHub Actions 云端打包 APK（无需本地安装 Android Studio）。

## 目录结构

- `.github/workflows/build-apk.yml`：自动补全 `android/` 并编译 Release APK。
- `assets/archive.json`：内置离线数据快照。
- `lib/theme/ir_theme.dart`：深黑 `#000000` + `#6B5BFF` 靛紫主题。
- `lib/data/archive_models.dart` / `archive_repo.dart`：数据模型与离线优先同步仓库。
- `lib/pages/`：首页、笔记（含 Markdown 阅读器）、相册、时间图谱。

## 使用步骤

1. 在网页仓库 `E:\IRinsho\IRinsho_web` 运行：
   ```powershell
   npm run export:archive
   ```
   将生成的 `public\data\archive.json` 复制覆盖本仓库的 `assets\archive.json`（并推送网页仓库以便 App 联网同步）。
2. 新建 GitHub 仓库（如 `IRinsho_app`），把本目录推送到 `main` 分支。
3. 打开 GitHub 仓库的 **Actions** 页面，等待 `Build Android APK` 完成，下载 `irinsho-apk` 中的 `app-arm64-v8a-release.apk` 安装到手机即可。
