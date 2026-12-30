<div align="center">

# LC高级后台

**LiveContainer 多任务的 iOS 式卡片后台**

[![Release](https://img.shields.io/github/v/release/ZhipengRen/LC-Advanced-Background?style=flat-square)](https://github.com/ZhipengRen/LC-Advanced-Background/releases)
[![Downloads](https://img.shields.io/github/downloads/ZhipengRen/LC-Advanced-Background/total?style=flat-square)](https://github.com/ZhipengRen/LC-Advanced-Background/releases)
[![Stars](https://img.shields.io/github/stars/ZhipengRen/LC-Advanced-Background?style=flat-square)](https://github.com/ZhipengRen/LC-Advanced-Background/stargazers)
![Platform](https://img.shields.io/badge/platform-iOS-lightgrey?style=flat-square)

[简体中文](#lc高级后台) | [English](#lc-advanced-background-english)

<img src="docs/lock-clear.gif" width="300" alt="卡片切换器演示">

</div>

## 功能

- 打开多任务应用时官方侧栏和顶栏不出现，应用直接全屏；屏幕边缘一条透明液态玻璃细条（可拖动换边、记位置）。
- 点细条打开 iOS 式卡片切换器：点卡片切换，上滑关闭，点击空白处收起所有任务窗口并返回 LiveContainer 主界面，点击底部「清理」并确认后关闭未锁定的应用，关闭无翻页动画。
- 长按卡片切换为可拖动、可缩放的小窗，小窗常驻顶层，手动最小化才收起；标题栏左侧图标弹出官方菜单（含画中画），右侧三个独立液态玻璃按钮，颜色可跟随应用图标。
- 长按细条调宽度、高度、透明度、圆角和形状预设；卡片缩略图为应用自身画面。
- 界面语言跟随系统（中文 / English），保活面板另有语言和更新选项；已在 iOS 27.2.1–27.3.1 测试。

版本更新内容见 [Releases](https://github.com/ZhipengRen/LC-Advanced-Background/releases)。

同作者的另一个插件：[源+ Sources+](https://github.com/HHYWYH/LC-SourcesPlus)。

## 演示

| 卡片切换器 | 小窗 |
| --- | --- |
| <img src="docs/lock-clear.gif" width="240" alt="卡片切换器"> | <img src="docs/window.gif" width="240" alt="小窗拖动吸附与缩放"> |
| **锁定与清理（旧版演示）** | **细条设置（旧版演示）** |
| <img src="docs/switcher.gif" width="240" alt="下拉锁定与清理全部"> | <img src="docs/strip-settings.gif" width="240" alt="细条设置面板"> |

## 安装

1. 下载 Release 里的 `LCAdvancedBackground.dylib`；
2. 推荐使用最新版 LiveContainer：从 Add-ons 管理导入（放进 `Tweaks/UIAddOns`），点 **Sign** 签名（不签名会报 `code signature invalid`），不需要开「注入到 LiveContainer 自身」开关；
   旧版稳定版（3.8.0 等，已被官方标记为过时）：「模块」页**根目录**导入并 Sign，开启开发者模式「注入到 LiveContainer 自身」；
3. 彻底重启 LiveContainer（更新后第一次启动可能仍运行旧副本，再重启一次生效）；
4. 建议开启多任务设置「默认以多任务模式启动」和「以最大化启动」。

只在主 LiveContainer 生效（LC2/LC3 是启动器，无模块页）；普通模式启动的应用不受影响。

## 多任务与保活设置

长按多任务细条打开 ImmortalizerJailed 设置面板。向上滚动到「多任务」，可调整形状、宽度、高度、透明度、圆角和小窗按钮取色。选择预设后可继续微调，设置即时保存。

| 全局保活（示意图） | 多任务（同一页下方） |
| --- | --- |
| <img src="docs/keepalive-preview.png" width="240" alt="全局开关与模式"> | <img src="docs/multitask-preview.png" width="240" alt="多任务与应用诊断"> |

已内置 [ImmortalizerJailed 4.0.0](Vendor/ImmortalizerJailed/NOTICE.md)（GPL v3 或更高版本）。请勿重复注入独立版。重启多任务应用后，**长按屏幕边缘的多任务细条**，直接设置全局保活开关、保活模式和生命周期抑制。正在运行和以后启动的多任务应用共用设置，挂起的应用恢复后同步。

- 读取已有全局配置，忽略旧的单应用保活偏好。首次使用默认关闭保活、自动选择模式、开启生命周期抑制。卡片锁定只影响清理操作。
- 模式可选自动、应用音频、静音音频、画中画、定位和限时后台任务。切换离开画中画或定位会取消该模式的启用状态。各应用根据自身能力和授权选择可用的备用模式。
- [当前应用的状态、权限和诊断语言](docs/diagnostics-preview.png)直接显示在「多任务」下方。轻点「诊断」进入分组详情页，可运行检查、查看日志、复制或分享报告和清空日志。
- GitHub 和更新检查固定显示在设置页底部，不依赖前台应用。GitHub 打开[本仓库](https://github.com/ZhipengRen/LC-Advanced-Background)。自动检查由宿主统一执行，默认关闭。手动和自动检查均对比当前插件版本与[本仓库最新正式版](https://github.com/ZhipengRen/LC-Advanced-Background/releases/latest)。
- 音频保活和画中画需要签名前在应用的 `Info.plist` 中声明 `UIBackgroundModes` 的 `audio`。插件不会修改该文件。缺少后台能力时，系统可能只允许短时间运行。
- 定位模式需要 `location` 后台模式、使用说明和用户授权，会增加耗电。若应用无法正常保存状态，请关闭生命周期抑制或停用保活。
- 仅在识别到 `LP_HOME_PATH` 的多任务访客中加载保活功能。宿主和普通启动模式不启用。

## 插件更新

检测到更高版本时，弹窗显示本仓库的发布说明。点「取消」不会下载插件，稍后可在设置中点「查看更新」。点「下载并替换」后，插件按发布记录校验文件大小和 SHA-256，调用 LiveContainer 签名，备份当前文件后原子替换。自动签名失败或不可用时仍会替换为校验通过的新版文件。**请先在 LiveContainer 的 Add-ons（旧版为「模块」）中点击 Sign，签名成功后再重启 LiveContainer 和多任务应用。**

自动替换需要可写的 `Tweaks/UIAddOns` 或 `Tweaks` 安装目录。下载、校验、备份或替换失败时保留原文件，可打开发布页手动安装。上一版备份位于宿主容器的 `Library/Application Support/LCAdvancedBackground/previous.dylib`。

## 救回

LC 打不开或卸载时：用「文件」App 删除 `Documents/Tweaks`（含 `UIAddOns`、`global` 子文件夹）里的 dylib，并一并删除 App Group `LiveContainer/Tweaks`（含 `global`）里的副本，再打开 LC。

## 引用项目声明与致谢

LC高级后台是独立维护的第三方插件。感谢以下开源项目的作者和贡献者。

- **[LiveContainer](https://github.com/LiveContainer/LiveContainer)** 提供多任务运行环境和窗口管理功能。本插件基于这些功能实现卡片切换和小窗操作。感谢维护团队提供[多任务文档](https://livecontainer.github.io/docs/guides/multitask)。
- **[ImmortalizerJailed 4.0.0](https://github.com/sergealagon/ImmortalizerJailed/tree/82da7fa2cdbeaadbde70624313c7150598023eb7)**（© 2025 Serge Alagon）。本插件内置并修改了该项目的保活、设置和诊断代码，使多个应用可以共用保活设置，并通过宿主查看各应用的诊断信息。具体改动见[第三方代码说明](Vendor/ImmortalizerJailed/NOTICE.md)。

ImmortalizerJailed 采用 [GNU GPL v3 或更高版本](Vendor/ImmortalizerJailed/LICENSE)。再分发包含该代码的 `LCAdvancedBackground.dylib` 时，请遵守 GPL，保留版权和许可声明，并按许可要求提供与该版本对应的完整源码及[构建脚本](.github/workflows/build-dylib.yml)。

## 社区变体

- [EnderMinecraft 的 iPadOS 风格变体](https://github.com/EnderMinecraft/LC-Advanced-Background)：小窗顶栏改为 iPadOS 式红黄绿三色点 + 居中标题，由作者自行维护。基于较早版本，可能不含主线最新修复；主线不提供支持。

---

# LC Advanced Background (English)

## Features

- The official Dock and window bar never appear in multitask; apps open full-screen, with a transparent liquid-glass strip at the screen edge (draggable, position remembered).
- Tap the strip for an iOS-style card switcher: tap to switch, swipe up to close, Minimize / Clear / Back glass buttons, no page-flip on close.
- Long-press a card for a draggable, resizable floating window that stays on top until minimized manually; the title-bar icon opens the official menu (including Picture in Picture), and the three glass buttons can tint to the app icon.
- Long-press the strip to adjust width, height, opacity, corner radius and shape presets; card thumbnails show the app's own screen.
- UI language follows the system (Chinese / English), with separate language and update preferences in the keep-alive panel; tested on iOS 27.2.1–27.3.1.

See [Releases](https://github.com/ZhipengRen/LC-Advanced-Background/releases) for what's new in each version.

Also by the same author: [Sources+](https://github.com/HHYWYH/LC-SourcesPlus).

## Demo

| Card switcher | Floating window |
| --- | --- |
| <img src="docs/lock-clear.gif" width="240" alt="Card switcher"> | <img src="docs/window.gif" width="240" alt="Floating window drag, snap and resize"> |
| **Lock & clear** | **Strip settings (older demo)** |
| <img src="docs/switcher.gif" width="240" alt="Pull-down lock and clear all"> | <img src="docs/strip-settings.gif" width="240" alt="Strip settings panel"> |

## Install

1. Download `LCAdvancedBackground.dylib` from the Release;
2. Latest LiveContainer recommended: import it from the Add-ons manager (into `Tweaks/UIAddOns`) and tap **Sign** (without signing it fails with `code signature invalid`); the **Inject into LiveContainer itself** toggle is not needed;
   Older stable builds (3.8.0 etc., marked outdated upstream): import it into the **root** of the **Modules** page, Sign it, and enable **Inject into LiveContainer itself** in developer settings;
3. Fully restart LiveContainer (the first launch after updating may still run the old copy; restart once more);
4. Enabling "Launch in multitask mode" and "Launch maximized" is recommended.

Main LiveContainer only (LC2/LC3 are launcher-only); classic launches are unaffected.

## Multitasking and keep-alive

Long-press the edge strip to open the ImmortalizerJailed sheet. Scroll down to Multitasking for strip presets, dimensions, opacity, corner radius and window button tint. Changes apply immediately. [Preview the upper section](docs/keepalive-preview.png) or [the lower section](docs/multitask-preview.png).

[ImmortalizerJailed 4.0.0](Vendor/ImmortalizerJailed/NOTICE.md) (GPL v3 or later) is included. Avoid injecting a second copy. Relaunch guests after upgrading. Long-press the edge strip to set the global switch, mode (including PiP and location) and lifecycle suppression for all multitask guests. Suspended guests sync on resume. Existing global preferences are used, with keep-alive off, Auto mode and lifecycle suppression on as defaults. Each guest falls back according to its capabilities. Guest status, permissions and language appear below Multitasking. The host always shows update controls and the GitHub repository link at the bottom, even if no guest responds. Tap Diagnostics to open the grouped report, run checks, copy or share the report and clear logs. Manual and automatic checks compare the installed plugin version with the latest stable release of ZhipengRen/LC-Advanced-Background on GitHub. Automatic checks default to off. Card locking only protects against Clear. The integration requires a guest with `LP_HOME_PATH`.

Audio and PiP need `audio` in `UIBackgroundModes` before signing. The plugin leaves the plist unchanged. Without a background mode, runtime may be limited. Location requires the location mode, a usage description and permission, and consumes extra power. Disable lifecycle suppression if the app fails to save state.

## Plugin updates

When a newer stable release is found, review its notes and choose **Download and replace** or **Cancel**. Cancel skips the download. Use View update to reopen the prompt. The updater verifies the asset size and SHA-256, asks LiveContainer to sign the staged file, backs up the installed plugin and replaces it atomically. If automatic signing fails or is unavailable, the verified new file is still installed. **Tap Sign in Add-ons (Modules on older versions) before restarting LiveContainer and its guests.** Download, validation, backup or replacement failures leave the original file in place.

## Rescue

If LiveContainer won't open, or to uninstall: delete the dylib from `Documents/Tweaks` (including the `UIAddOns` and `global` subfolders) via the Files app, delete the mirrored copies in the App Group's `LiveContainer/Tweaks` (including `global`) too, then reopen LC.

## Third-party projects and acknowledgments

LC Advanced Background is an independently maintained third-party plugin. We thank the authors and contributors of the following open-source projects.

- **[LiveContainer](https://github.com/LiveContainer/LiveContainer)** provides the multitasking environment and window management features that power the card switcher and floating windows. We also thank the maintainers for their [multitasking guide](https://livecontainer.github.io/docs/guides/multitask).
- **[ImmortalizerJailed 4.0.0](https://github.com/sergealagon/ImmortalizerJailed/tree/82da7fa2cdbeaadbde70624313c7150598023eb7)** (© 2025 Serge Alagon). We included and adapted its keep-alive, settings and diagnostics code so apps can share keep-alive preferences and users can view per-app diagnostics in the host. See the [third-party notice](Vendor/ImmortalizerJailed/NOTICE.md) for details.

ImmortalizerJailed is licensed under the [GNU GPL v3 or later](Vendor/ImmortalizerJailed/LICENSE). When redistributing `LCAdvancedBackground.dylib` with this code, comply with the GPL, retain the copyright and license notices, and provide the complete corresponding source and [build scripts](.github/workflows/build-dylib.yml) for that version as required by the license.

## Community Variants

- [EnderMinecraft's iPadOS-style variant](https://github.com/EnderMinecraft/LC-Advanced-Background): floating-window bar with iPadOS-style traffic-light controls and a centered title, maintained by its author. Based on an earlier version and may not include the latest mainline fixes; not supported by the mainline.
