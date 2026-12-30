## LC高级后台 v0.9.8

- 移除实验性的屏幕底边上划手势，修复上划时误开多任务卡片的问题。点边缘细条仍可打开多任务，上划卡片仍可关闭应用。
- 发现新版本时显示更新说明，可选择「下载并替换」或「取消」。自动签名失败仍会保留新版，请手动 Sign 成功后再重启。
- 应用状态、权限和诊断语言直接显示在多任务设置下方。点击「诊断」进入原版分组详情页，支持运行检查、复制、分享和清空日志。
- 多任务设置并入 ImmortalizerJailed 面板。长按细条即可选择形状、调整尺寸和开关小窗按钮取色。
- 内置 ImmortalizerJailed 4.0.0。长按多任务细条可统一设置所有多任务应用的保活开关、模式（含画中画和定位）及生命周期抑制。权限、诊断和语言仍按应用处理。GitHub 和更新检查固定显示在设置底部，手动和自动检查均查询本仓库的最新正式版。
- 在 Add-ons 导入并签名后，重启 LiveContainer 和多任务应用。请先移除单独注入的 ImmortalizerJailed，避免重复加载。
- 音频和画中画需要应用声明后台音频模式。插件不会改写 Info.plist。若应用退出时无法保存状态，请关闭生命周期抑制。

## What's new in v0.9.8

- Removed the experimental bottom-edge gesture that could open the switcher unintentionally. Tap the edge strip to open the switcher and swipe up on a card to close the app.
- Review release notes before choosing Download and replace or Cancel. If automatic signing fails, the verified new file stays installed. Sign it manually before restarting.
- App status, permissions and preferences appear below Multitasking. Diagnostics opens the original grouped report.
- Strip presets, sliders and window button tint now share the ImmortalizerJailed sheet.
- Multitask guests include ImmortalizerJailed 4.0.0. Long-press the strip to set the global switch, mode (including PiP and location) and lifecycle suppression. Permissions, diagnostics and language remain app-specific. GitHub and update controls are always visible in the host settings. Manual and automatic checks use the latest stable release of this repository.
- Remove any separately injected copy, sign the add-on and relaunch LiveContainer and guests. Audio and PiP require the audio background mode. Disable lifecycle suppression if an app fails to save state.

感谢 / Thanks to [LiveContainer](https://github.com/LiveContainer/LiveContainer) and [ImmortalizerJailed](https://github.com/sergealagon/ImmortalizerJailed) © 2025 Serge Alagon · GPL v3 or later · [修改说明 / Integration notes](https://github.com/ZhipengRen/LC-Advanced-Background/blob/v0.9.8/Vendor/ImmortalizerJailed/NOTICE.md)
