# MarkerPad

MarkerPad 给 REAPER 工程标记提供中文编辑窗口。可以修改名称、颜色、编号和位置，也可以用六组预设快速打点。

## 安装

在 [ReaPack](https://reapack.com/) 导入[仓库索引](https://github.com/Hansonwav/ReaHanson_Script/raw/main/index.xml)，搜索 `MarkerPad` 并安装。打开 REAPER 的主动作列表，搜索 `MarkerPad`。首次安装不会改动已有键鼠设置。

| 动作 | 建议快捷键 | 用途 |
| --- | --- | --- |
| New marker | 小键盘 Enter | 打开新建标记窗口 |
| Quick marker | Alt + 小键盘 Enter | 使用当前预设直接打点 |
| Toggle marker editing | 运行一次即可 | 启用或关闭时间线上的标记编辑 |

启用编辑后，单击或双击标记编号只打开一个 MarkerPad。双击区域仍设置循环范围。再次运行开关可恢复 REAPER 的默认鼠标动作。已有自定义单击或双击绑定时，脚本会保留原设置。切换安装路径时，请先用旧版开关恢复默认鼠标动作。

## 使用

- **锁定时间**　默认固定到打开窗口时的位置。点击锁或时间可跟随播放头，停止时跟随编辑光标。再次点击可锁定当前位置。编辑已有标记时，保留锁定即可只改名称和颜色。
- **选择颜色**　在窗口内按 Ctrl + 1–8 或 Alt + 1–8，或用鼠标点击色块。也可以恢复默认颜色或自选颜色。
- **保存预设**　选择预设位，点「保存预设」。只保存名称和颜色。临时更改后直接插入不会覆盖预设。
- **确认和取消**　Enter 确认，Esc 取消。编号留空时，新标记自动编号，已有标记保留原编号。

## Compatibility and manual installation

Tested on REAPER 7.82 for Windows x64. The native Chinese editor uses [js_ReaScriptAPI](https://github.com/juliansader/ReaExtensions) and the bundled `lib/MarkerPadWindow.exe`. The window runs locally while the editor is open. Its temporary file carries marker and preset data and is removed on close. REAPER may release the audio device while stopped if configured to close it when inactive.

The Lua fallback requires [ReaImGui](https://github.com/cfillion/reaimgui) 0.10 or later. Install it through ReaPack if you prefer to omit the Windows executable. For manual setup, copy this entire folder into the REAPER resource directory under `Scripts/MarkerPad`, keep the `lib` folder in place, and load the five top-level Lua actions. Assign the suggested shortcuts in the Main action list. Run **Toggle marker editing** once to enable click editing and again before uninstalling.

## Windows build

The native editor's [C++ source](lib/MarkerPadWindow.cpp) is included. To rebuild it, close MarkerPad and run this command from the package directory in an x64 Native Tools Command Prompt for Visual Studio 2022 with the Windows SDK installed.

```bat
cl /nologo /MT /W3 /EHsc /std:c++17 /utf-8 /O2 /D_WIN32_WINNT=0x0A00 /Fe"lib\MarkerPadWindow.exe" "lib\MarkerPadWindow.cpp" /link /MANIFEST:EMBED /SUBSYSTEM:WINDOWS /DYNAMICBASE /NXCOMPAT
```

The SHA-256 digest of the bundled 1.0 executable is `28e7d8507b17aae31cc3a2c0f118d1d7076c5f87c4cc99c2e97ef49efa6b1bb9`.
