# VRClocus Windows 安装程序

`Installer.cs` 与 `Uninstaller.cs` 是一套自包含的轻量安装器：

- 输出一个安装 exe：`dist\VRClocus_Setup_1.1.1.exe`
- 默认安装目录：`D:\VRClocus`，可在界面中修改或通过“浏览...”选择
- 创建开始菜单入口（启动、卸载）和可选的桌面快捷方式
- 在当前用户的“应用和功能”中登记卸载信息
- 卸载时根据安装清单删除程序文件、快捷方式和注册信息，不会递归删除安装目录中的其他文件
- 从旧版“VRC 报时器”覆盖升级时，会清理旧名称的桌面/开始菜单快捷方式、旧 `vrc_clock_gui.exe` 和旧清单中已不再使用的文件
- 安装器与卸载器以当前用户权限运行；本机默认目录 `D:\VRClocus` 当前用户可写。如果目标位置受保护或不可写，会提示没有权限

## 重新构建

先构建 Flutter Windows Release：

```powershell
cd gui
flutter build windows --release
```

再在仓库根目录运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\installer\build.ps1
```

构建脚本会：

1. 用 .NET Framework 自带的 `csc.exe` 编译 `floating\FloatingCard.cs` 为 `VRClocusFloat.exe`（独立翻译悬浮卡片），放在 GUI Release 目录
2. 用 Windows SDK 的 `Windows.winmd` 和 .NET Framework 的 `System.Runtime.WindowsRuntime.dll` 编译 `location\VRClocusLocation.cs` 为 `VRClocusLocation.exe`（Windows 定位辅助程序），放在 GUI Release 目录
3. 用 `csc.exe` 编译 `filedialog\FileDialog.cs` 为 `VRClocusFileDialog.exe`（设置导入导出用的系统文件选择对话框），放在 GUI Release 目录
4. 把 `gui\build\windows\x64\runner\Release` 的内容（包含 `VRClocusFloat.exe`、`VRClocusLocation.exe` 和 `VRClocusFileDialog.exe`）复制到临时 payload 目录
5. 编译 `uninstall.exe`
6. 生成 payload zip，并把 zip 作为嵌入资源编入单个安装 exe
7. 输出 `dist\VRClocus_Setup_1.1.1.exe`

安装包未做代码签名，首次运行时 Windows SmartScreen 可能显示“Windows 已保护你的电脑”；点击“更多信息 → 仍要运行”即可。
