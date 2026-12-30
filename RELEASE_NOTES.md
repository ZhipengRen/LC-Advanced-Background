## LC高级后台 v0.9.9

- 点击边缘细条直接打开多任务。卡片通过 iOS 私有接口显示实时画面，省去等待截图和替换缓存图片的过程。接口或应用场景不可用时显示图标和名称。
- 支持在整个多任务界面左右滑动。点按重叠卡片时进入最上层应用，预览期间拦截触摸，避免误操作小窗内的内容。
- 横滑时相邻卡片先分开再交换前后顺序。点按进入应用时，卡片在原位放大，减少左上角画面错位。
- 在卡片界面返回桌面或切换到其他应用时，自动收起任务窗口并关闭预览。再次打开 LiveContainer 直接回到主界面，避免恢复时出现黑色卡片。插件不会主动结束这些应用。

升级后请重启 LiveContainer 和多任务应用。若自动签名失败，请先在 Add-ons（模块）中手动 Sign。

## What's new in v0.9.9

- Tapping the edge strip opens the switcher without waiting for screenshots. Cards mirror live app layers through a private iOS API and fall back to the app icon and name when the API or scene is unavailable.
- Swipe anywhere in the switcher. Tapping overlapping cards selects the topmost app. The switcher intercepts touches to prevent accidental input in floating windows.
- Cards ease apart before changing their stacking order. Opening an app expands its card in place to reduce clipping in the upper-left corner.
- Leaving LiveContainer while the switcher is open minimizes task windows and dismisses the preview. Returning shows the LiveContainer home screen to avoid black cards. The plugin does not terminate the apps.

Relaunch LiveContainer and its guests after updating. If automatic signing fails, tap Sign in Add-ons (Modules) first.

感谢 / Thanks to [LiveContainer](https://github.com/LiveContainer/LiveContainer) and [ImmortalizerJailed](https://github.com/sergealagon/ImmortalizerJailed) © 2025 Serge Alagon · GPL v3 or later · [修改说明 / Integration notes](https://github.com/ZhipengRen/LC-Advanced-Background/blob/v0.9.9/Vendor/ImmortalizerJailed/NOTICE.md)
