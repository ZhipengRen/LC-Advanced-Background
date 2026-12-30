## LC高级后台 v0.9.7

- 打开多任务时，缩小动画和卡片共用同一张预览图，避免旧页面闪过后再刷新。若截图超时，本次沿用缓存。
- 从 LiveContainer 桌面重新打开已运行的全屏应用后，再次打开多任务时，该应用排在首位。
- 点击卡片外的空白处即可收起所有任务窗口，返回 LiveContainer 主界面。应用仍保留在任务列表中。
- 底部仅保留居中的红色「清理」按钮。确认后只关闭未锁定的应用，未保存的内容可能会丢失。

安装：推荐最新版 LiveContainer，将 dylib 放进 `Tweaks/UIAddOns` 文件夹并 Sign，不要开「注入到 LiveContainer 自身」开关；旧版稳定版（3.8.0 等，已被官方标记为过时）仍用模块根目录 + 注入开关。更新后重启一次 LiveContainer 即可，客体截图会自动同步，无需手动复制第二份。

## What's new in v0.9.7

- The opening animation and task card now share one preview to prevent a flash of stale content. If capture times out, the switcher keeps the cached preview for that session.
- Reopening a running full-screen app from LiveContainer moves it to the first card the next time you open the switcher.
- Tap outside the cards to minimize all windows and return to LiveContainer. Tasks remain in the switcher.
- The bottom bar now has a single centered red Clear button. After confirmation, it closes unlocked apps only. Unsaved changes in those apps may be lost.

Install: latest LiveContainer recommended — place the dylib in `Tweaks/UIAddOns` and Sign it, without the "Inject into LiveContainer itself" toggle; older stable builds (3.8.0 etc., marked outdated upstream) still use the Modules root plus the inject toggle. Restart LiveContainer once after updating — guest capture syncs automatically, no second copy to maintain.
