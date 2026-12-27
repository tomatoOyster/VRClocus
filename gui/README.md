# vrc_clock GUI

VRClocus 的 Flutter Windows 桌面界面。完整的界面说明、截图、构建方式和 CLI 文档请查看仓库根目录的 [README.md](../README.md)。

## 运行

```powershell
flutter pub get
flutter run -d windows
```

## 构建

```powershell
flutter build windows --release
```

输出位于 `build\windows\x64\runner\Release\VRClocus.exe`，运行时需要和同目录的 `data` 文件夹及 `flutter_windows.dll` 一起分发。

## 测试

```powershell
flutter analyze
flutter test
```
