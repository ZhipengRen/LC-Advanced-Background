# ImmortalizerJailed 4.0.0

Copyright (C) 2025 Serge Alagon. [Upstream source](https://github.com/sergealagon/ImmortalizerJailed/tree/82da7fa2cdbeaadbde70624313c7150598023eb7) is distributed under [GNU GPL v3](LICENSE) or later as stated in main.m.

On 2026-12-30 LCAdvancedBackground adapted main.m to start once in multitask guests and apply shared settings from the host edge strip. The standalone orb was omitted and IMUI.m no longer filters its window. IMState.h and IMState.m apply shared keep-alive, mode and lifecycle preferences from the host. UI/IMControlSheetViewController.h and .m reuse the sheet for host multitasking controls. Guest permissions and language appear below multitasking controls. The host owns update checks and the repository link. Support/IMUpdateChecker.h and .m now compare LCAdvancedBackground’s build version against ZhipengRen/LC-Advanced-Background releases. IMDiagnosticsSheetViewController.h and .m present the grouped report in the host using guest snapshots and guest-side actions. XcodeGen runs the upstream translation compiler before compilation. The Theos build, tests and IPA patcher are omitted.

When redistributing the combined dylib, comply with the GPL, including providing the corresponding source and build scripts for the combined work. Build from the repository root with XcodeGen and Xcode as shown in .github/workflows/build-dylib.yml.
