# VRClocus

用 Dart 和 VRChat OSC 实现的自动报时、硬件/网络状态、翻译、位置展示与桌面工具 **VRClocus**，包含 **Flutter Windows 桌面界面** 和 **CLI**。当前版本为 **V2.1.2 正式版（哔哩哔哩直播弹幕桥）**。

![VRClocus界面](docs/gui-preview.png)

## 桌面界面（GUI）

`gui/` 是一个 Flutter Windows 桌面应用，复用核心库的日期格式、时区、精度和 OSC 发送逻辑。左侧有“报时”“硬件”“网络”“翻译”“位置”“设置”“关于”七个入口；每个功能页面都是左边看预览和控制，右边修改设置。独立的原生翻译悬浮卡片 `VRClocusFloat.exe`（始终置顶、可拖动）不会自动启动，需在主界面“翻译”页点击“打开悬浮卡片”手动打开。

主程序、安装程序、卸载程序和原生辅助程序统一使用角色 Logo 作为应用图标：源图位于 `gui/windows/runner/resources/app_icon.png`，生成的 16～256 多尺寸 `app_icon.ico` 会嵌入 `VRClocus.exe`，安装程序也会重新设置桌面与开始菜单快捷方式使用该图标。

### 安装程序（单个 exe）

运行 `dist\VRClocus_Setup_2.1.2.exe`，按界面提示安装即可。它是一个自包含的安装程序，里面已经嵌入完整的 GUI 文件：

- 默认安装到 `D:\VRClocus`，可以直接修改输入框，或点击“浏览...”选择其他位置。
- 安装到开始菜单，并可选择创建桌面快捷方式。
- 安装完成后可选择立即启动 VRClocus。
- 在 Windows 的“应用和功能”中登记卸载信息；开始菜单中也有“卸载 VRClocus”。
- 卸载器按安装清单删除程序文件、快捷方式和注册信息，不会删除安装目录里的其他文件。
- 本机默认位置 `D:\VRClocus` 无需管理员权限；如果选择 `C:\Program Files` 等受保护目录，会提示没有写入权限。

![VRClocus安装程序](docs/installer.png)

安装程序当前未做代码签名，首次运行时 Windows SmartScreen 可能提示“Windows 已保护你的电脑”，选择“更多信息 → 仍要运行”即可。

### 免安装版本

已构建好的 Windows x64 版本：

- 解压 `dist/VRClocus-2.1.2-windows-x64.zip` 后运行里面的 `VRClocus.exe`
- 或直接运行 `build\VRClocus\VRClocus.exe`

`VRClocus.exe` 需要和 `data` 文件夹、`flutter_windows.dll` 放在一起，不能只复制 exe 文件；同目录的 `VRClocusFloat.exe` 是独立翻译悬浮卡片，`VRClocusLocation.exe` 是位置页使用的 Windows 定位辅助程序，`VRClocusFileDialog.exe` 是设置导入导出使用的系统文件选择对话框，也需要保留。Flutter Windows 目前不支持把桌面应用静态编译成单个独立 exe；安装程序只是把这套文件嵌入并安装到所选目录，官方免安装分发方式仍然是这种“exe + DLL + data 文件夹”目录或 zip。

### 从源码运行

需要 Flutter `3.50.3` / Dart `3.14.3`。Windows 桌面工具链已经安装完成。

```powershell
cd gui
flutter pub get
flutter run -d windows
```

构建 Release：

```powershell
cd gui
flutter build windows --release
```

输出在 `gui\build\windows\x64\runner\Release\VRClocus.exe`。

SteamVR HUD 的独立 helper 由 `vr\build.ps1` 使用 g++（MinGW-w64）和内置的 OpenVR SDK 编译。执行 `installer\build.ps1` 时会自动调用它；只构建 GUI 时可单独运行：

```powershell
powershell -File .\vr\build.ps1
```

输出 `VRClocusVRHud.exe` 和 `openvr_api.dll` 到 GUI Release 目录。最终安装包会同时包含这两个文件。

### 界面功能

- 打开后默认处于“已停止”，不会自动发送；点击“开始报时”后立即发送一次，之后按设定间隔持续发送。
- 运行期间显示绿色“运行中”，设置项自动锁定，只可停止或查看；点击“停止报时”后可以继续修改设置。
- “立即发送”用于在停止状态下发送一次，不会启动定时器。
- 左侧大号主时钟与“发送到 VRChat 的内容”每秒刷新，方便核对实际发送的文本；即使刷新间隔设为 5 分钟，界面预览仍每秒显示当前时间。
- 显示累计发送次数、最近发送时间和发送失败信息。发送失败时会保留运行状态，并在下个周期自动重试。
- 刷新间隔：数字 + 秒 / 分钟 / 小时，最长 365 天。
- 主时区：点击时区选择器打开搜索对话框，支持常用时区、全部内置 IANA 时区、`UTC+5:30` 这类固定偏移，以及 `local` 系统本地时区；IANA 时区会自动处理夏令时。
- 时间精度：秒（`12:45:21`）、分（`12:45`）、时（`12`）或仅日期（`2026-12-20`）。
- “显示日期”“显示 UTC 时间”开关。选择“仅日期”时，日期强制显示、UTC 自动隐藏，两个开关会锁定。
- VRChat OSC 地址和端口可在界面中修改，默认 `127.0.0.1:9000`。
- 界面显式固定为简体中文（`zh-CN`），并为“开始发送”“立即发送”等按钮指定简体中文字体回退顺序（Microsoft YaHei UI / Microsoft YaHei / SimSun），避免部分电脑因系统区域设置或字体回退把按钮文字显示成繁体或异体字形。

### 硬件页

点击左侧“硬件”入口进入硬件状态页。它通过同一个 OSC `/chatbox/input` 地址，把当前硬件摘要发送到 VRChat 聊天框。

![硬件状态页](docs/gui-hardware.png)

- 实时显示 CPU 占用率（大号数字）、CPU 当前平均频率、温度（Windows ACPI 热区）、GPU 占用率、显存占用率与已用/总容量、内存占用率与已用/总容量、系统盘占用率与已用/总容量。
- 显示 CPU 型号、逻辑线程数和 GPU 名称；Windows 下通过 Win32 API（`GetSystemTimes`、`CallNtPowerInformation`、`GlobalMemoryStatusEx`、`GetDiskFreeSpaceExW`）、PDH 性能计数器（`\GPU Engine(*)\Utilization Percentage`、`\GPU Adapter Memory(*)\Shared Usage`、`\GPU Adapter Memory(*)\Dedicated Usage`、`\Thermal Zone Information(*)\High Precision Temperature`、`\Thermal Zone Information(*)\Temperature`）以及注册表中的硬件名称读取，不依赖额外的第三方监控服务，也不会启动外部监控进程。
- CPU 频率与 CPU 占用是两个独立选项，可以只显示其中一个，也可以同时显示，互不冲突。当前频率取活跃逻辑处理器 `CurrentMhz` 的平均值（`GHz`，保留两位小数）。
- GPU 占用率取当前活跃显卡的全部进程 GPU 引擎计数器中的最高值（与任务管理器中“GPU 利用率”的口径相近）。
- 显存占用读取活动适配器的专用显存和共享显存用量：独立显卡通常使用专用显存，容量取显卡注册表中的 `HardwareInformation` 显存大小；核显等共享显存用量更高时显示共享显存，共享显存上限按 Windows 通常口径取物理内存的一半。界面和消息会给出占用率与已用/总量；在核显上该数值代表共享显存。
- 温度从 Windows 的 `Thermal Zone Information` 性能计数器读取并换算为摄氏度（优先高精度传感器，取有效的最高读数）；这是主板 ACPI 热区温度，不一定等同于 CPU 核心温度。部分机器没有传感器或驱动不提供读数时，温度卡片显示“-- / 传感器不可用”，消息中会省略这一项。
- 默认每 2 秒发送一次，可改为秒 / 分钟 / 小时。
- 可自由选择消息中包含的内容：`CPU 占用`、`CPU 频率`、`温度`、`GPU 占用`、`显存占用`、`内存占用`、`内存容量`、`磁盘占用`、`磁盘容量`、`设备名称`、`线程数`、`运行时间`。至少需要选择一项；全部关闭时会禁用发送按钮并提示。
- **换行显示开关默认开启**：每项内容独立成行；为符合 VRChat 的 9 行上限，`GPU 占用` 与 `显存占用` 会合并在同一行，`温度` 会合并到 `CPU 占用` 或 `CPU 频率` 那一行（如 `CPU 12% | Temp 52C`），全部内容都选中时仍正好 9 行。关闭后恢复原来的单行格式。
- 可填写自定义消息前缀和后缀（各最多 24 字符），例如 `[PC]`、`#VR`。
- 消息最多 144 字符（换行符也计入），超出时优先保留占用数据并自动缩写设备名称；单行默认仍为 ASCII。
- “开始发送”“停止发送”“立即发送”与报时页的操作方式一致。
- 报时、硬件、网络和位置共用同一组 VRChat OSC 地址与端口。四个发送任务不会同时运行：启动其中一个会自动停止另外三个；切换左侧页面不会影响已运行的任务，入口旁会显示“运行中”。

硬件消息示例（默认开启换行显示，CPU 占用和 CPU 频率同时显示）：

```text
CPU 12% | Temp 52C
CPU 2.40GHz
GPU 38% | VRAM 50% (4.0/8.0GB)
RAM 50% (8.0/16.0GB)
C: 50% (100/200GB)
CPU: 12th Gen Intel(R) Core(TM) i9-12900H
GPU: Intel(R) Iris(R) Xe Graphics
```

关闭“换行显示”后（原来的单行格式）：

```text
CPU 12% | 2.40GHz | Temp 52C | GPU 38% | VRAM 50% (4.0/8.0GB) | RAM 50% (8.0/16.0GB) | C: 50% (100/200GB) | CPU: 12th Gen Intel(R) Core(TM) i9-12900H | GPU: Intel(R) Iris(R) Xe Graphics
```

![关闭换行显示后的单行硬件页](docs/gui-hardware-singleline.png)

### 位置页

点击左侧“位置”入口进入位置页，可通过 OSC `/chatbox/input` 输出当前位置。位置页默认不会在程序启动时读取位置，只有点击“读取位置”“开始发送”或“立即发送”后才会访问定位。

![位置页（截图使用示例坐标）](docs/gui-location.png)

- **位置来源 1：Windows 系统定位（默认）**。通过同目录的 `VRClocusLocation.exe` 调用 Windows `Windows.Devices.Geolocation.Geolocator`，由系统综合 Wi‑Fi、GPS 或网络定位，返回经纬度、系统精度半径（例如 `±25m`）和位置来源（例如 Wi‑Fi）。需要打开 Windows 设置 → 隐私和安全性 → 位置，开启位置服务并允许桌面应用访问位置。
- **位置来源 2：手动坐标**。可手动输入十进制度数：纬度 `-90～90`、经度 `-180～180`（南纬、西经用负数），适合 Windows 拒绝定位、没有传感器或只需要固定位置的场景；手动坐标没有系统精度。
- 默认输出为 `Loc 31.2304°N, 121.4737°E (±25m)`；可选“方向格式”（`31.2304°N, 121.4737°E`）或“数字格式”（`31.2304, 121.4737`）。
- 小数位数可自由选择 **1～6 位**，默认 4 位（约 10m 级）；同时提供 1 位（约 11km）、2 位（约 1km）、3 位（约 100m）、5 位（约 1m）、6 位（约 0.1m）的提示。小数位只改变输出四舍五入，不会让定位更准。
- 可开关“显示系统精度”；系统真实精度和输出小数位相互独立。Windows 实际精度较低时（例如 `±800m`），即使选择 6 位小数也会显示这个真实误差。
- 可选换行显示（`Lat ...`、`Lon ...`、`Accuracy ...` 每行一项）；可设置消息前缀和后缀（各最多 24 字符），消息最多 144 字符。
- 默认发送间隔 30 秒，可改为秒 / 分钟 / 小时。“读取位置”“开始发送 / 停止发送”“立即发送”复用现有 VRChat OSC 地址和端口；四个发送任务互斥，不会同时运行。
- 当前版本不显示海拔，也不做城市 / 街道逆地理编码；没有加入外部 IP 定位服务，不会把位置上传到其他服务器。
- 如果 Windows 未授权、位置服务关闭或无法获得定位，位置页会显示 Windows 返回的错误并提示到系统设置开启。没有传感器时不会编造坐标。
- 位置属于敏感信息；发送到 VRChat 后，所有能看到聊天框的人都会看到。系统定位的原始坐标只保存在内存中，不写入设置文件；设置文件只保存格式、精度、间隔、手动坐标和显示开关等偏好。

### 网络页

点击左侧“网络”入口进入网络状态页。它通过同一个 OSC `/chatbox/input` 地址，把当前网络状态发送到 VRChat 聊天框。

![网络状态页](docs/gui-network.png)

- 顶部实时显示 **vrchat.com 延迟**（VRChat 服务延迟），不再显示在线 / 离线状态。
- 下方“检测延迟”保持原来的独立 ICMP 检测，默认目标仍是 `223.5.5.5`，可在网络设置中改为任意 IPv4 地址（例如 `1.2.0.1`）；目标无效时会提示并禁用发送。
- VRChat 延迟通过解析并 ICMP ping `vrchat.com` 得到；如果当前网络对 `vrchat.com` 无响应（部分网络会屏蔽或劫持该域名），会自动回退到 VRChat 的服务域名 `api.vrchat.cloud`，避免顶部一直为空。这个回退不会修改下方 `223.5.5.5` 的检测设置。
- 还显示下载速度、上传速度、本机 IPv4 地址和当前网卡名称。
- 下载 / 上传速度使用 Windows PDH 的 `\Network Interface(*)\Bytes Received/sec` 和 `\Network Interface(*)\Bytes Sent/sec` 计数器，表示当前实时流量速率，不是网卡带宽上限。
- 自动选择当前物理网卡（优先 WLAN / 以太网，跳过 VMware / 虚拟网卡 / Loopback 等虚拟适配器），并显示对应的 IPv4 地址。
- 默认每 2 秒发送一次，可改为秒 / 分钟 / 小时。
- 可自由选择消息内容：`VRChat 延迟`、`延迟`（`223.5.5.5` 检测）、`下载速度`、`上传速度`、`本机 IP`、`网卡名称`。至少需要选择一项。
- 换行显示默认开启；可关闭恢复单行，并可设置消息前缀和后缀（各最多 24 字符）。
- 消息最多 144 字符（换行符也计入），过长时自动截断并添加省略号。
- “开始发送”“停止发送”“立即发送”与报时、硬件、位置页的操作方式一致；四个发送任务互斥，切换页面不会停止正在运行的任务。

网络消息示例：

```text
VRChat 312ms
Ping 18ms
Down 5.00Mbps
Up 1.00Mbps
IP 192.168.1.50
Adapter WLAN
```

### 翻译与独立悬浮卡片

启动 VRClocus 后**不会自动显示翻译悬浮卡片**。需要在主界面“翻译”页点击 **“打开悬浮卡片”**，才会启动独立的原生悬浮窗口（`VRClocusFloat.exe`）：无边框、小尺寸、始终置顶，可以按住标题或空白处拖动。它不属于主窗口内部，主窗口被遮挡或不在前台时仍可单独使用；关闭卡片后可以再次点击按钮重新打开，主程序退出时卡片会自动关闭。

![独立悬浮翻译卡片](docs/gui-floating-card.png)

- 卡片非常精简，只有一个中文输入框和“仅翻译”“翻译并发送”两个按钮；**目标语言、翻译 API、模型、API Key 和 OSC 设置全部在主界面“翻译”页配置**，卡片上不再放目标语言下拉框、结果输入框或设置控件。翻译状态和简短结果会显示在卡片底部的一行文字里。
- 卡片右上角“设置”只是一个链接按钮，用于把 VRClocus 主窗口带到前台。卡片与主程序通过本机 loopback 临时端口通信（每次启动使用随机 token），翻译和发送仍由主程序使用当前保存的 API 配置和共享 VRChat OSC 地址/端口。
- 卡片是 DPI-aware 的原生 WinForms 窗口，按系统缩放比例绘制，字体比旧版清晰；逻辑尺寸约 350×188，远小于主窗口。
- 主窗口“翻译”页用于说明和配置 API，也可以点击“打开应用内翻译对话框”使用功能相同的应用内对话框。

![翻译设置页](docs/gui-translate.png)

![应用内翻译对话框](docs/gui-translation-dialog.png)

- VRChat 聊天框限制为最多 144 字符、9 行；翻译结果超出时会提示缩短原文，不会强行发送。
- 目前支持中文 → 英文、中文 → 日语、中文 → 俄语三种方向；源语言固定为中文。目标语言在主界面“翻译”页或应用内对话框中切换；悬浮卡片始终使用主界面当前保存的目标语言。
- 不配置任何 API 时默认使用 Google 翻译。翻译 API、目标语言、API Key、API 地址和模型都会保存到设置文件，重启后恢复。
- API Key 等敏感内容只保存在本机的 `%APPDATA%\VRClocus\settings.json` 中（明文 JSON，未加密），请勿把设置文件或截图分享给他人；程序不会把 Key 写入日志。

内置翻译 API：

| 翻译 API | 需要填写 | 内置 API 地址 | 模型方式 |
| --- | --- | --- | --- |
| Google 翻译 | 无（默认） | Google 免费翻译接口 | — |
| 百度翻译 | App ID、密钥 | `https://fanyi-api.baidu.com/api/trans/vip/translate` | — |
| OpenAI | API Key（API 地址可修改） | `https://api.openai.com/v1/chat/completions` | 从 API 自动获取列表供选择（无需 Key 也可获取） |
| DeepSeek | 只需 API Key | `https://api.deepseek.com/chat/completions` | 从 API 自动获取列表供选择（无需 Key 也可获取） |
| MiniMax | 只需 API Key | `https://api.minimaxi.com/v1/chat/completions` | 从 API 自动获取列表供选择（无需 Key 也可获取） |
| 其他AI | API Key、API 地址由用户填写；模型可获取或手填 | 不内置，全部为空 | 自动获取列表 + 可手动填写 |

- **模型自动获取（无需 API Key）**：选择任意 AI 翻译 API 后，只要 API 地址可用，就会请求 `/models` 端点（从 Chat Completions 地址自动推导），把返回的模型列表填入下拉框供用户选择。API Key 非空时才会发送 `Authorization: Bearer`，Key 为空也会尝试获取，因此本地或免 Key 的 OpenAI 兼容接口无需填写 Key 就能获取模型列表。也可以点击“获取模型”手动刷新；获取失败时会显示错误，并保留内置候选列表或当前模型。
- **其他AI**：翻译 API 下拉列表中的选项，不内置任何默认 API Key、API 地址或模型（三个字段都为空），全部由用户自行填写。填写 API 地址后同样会自动获取模型列表，不需要 Key 也可点击“获取模型”；获取成功后可从下拉框选择模型，也可以直接手动填写模型。
- OpenAI、DeepSeek、MiniMax 都使用 OpenAI 兼容的 Chat Completions 接口；选择 OpenAI 时可以填入任意兼容的 API 地址。
- AI 翻译会注入系统提示词，要求模型“只输出翻译后的文本，不要输出解释、注释、原文、引号、前缀或任何额外内容”，并保留换行和标点。
- **自定义 AI 系统提示词**：主界面“翻译”设置底部的“AI 系统提示词”可以手动编辑，最多 4000 字符，仅对 OpenAI / DeepSeek / MiniMax / 其他AI 生效。留空使用默认提示词；支持 `{target}` 占位符，翻译时会替换为当前目标语言（英文/日语/俄语）。可以点击“恢复默认”清空自定义提示词；提示词会随设置保存、导出和导入。
- **翻译对话框体验优化**：输入区显示字符计数和“清空”按钮，打开对话框自动聚焦输入框；结果超出 VRChat 的 144 字符或 9 行限制时会标红并阻止发送；支持“复制译文”；翻译/发送过程中对应按钮显示进度；从翻译历史点击“使用这条”会把原文和目标语言带入对话框。
- 百度翻译会自动完成 `sign` 签名计算；目标语言会映射为百度接口要求的代码（日语的 `to=jp`）。
- 翻译 API 请求直接由程序发出，不使用浏览器或外部命令行程序。

### 直播（哔哩哔哩弹幕桥 · 正式功能）

侧边栏新增 **直播** 页面，只支持哔哩哔哩公开直播间；通过匿名只读方式把弹幕、礼物、舰长、醒目留言、进场/关注/分享事件经过滤后发送到 VRChat 聊天框：

- **连接方式**：输入直播间号或粘贴 `https://live.bilibili.com/...` 链接。主程序自己完成匿名 buvid、WBI 签名、获取弹幕服务器、WebSocket 连接、心跳与断线自动重连（指数退避，最长 30 秒）；不需要登录，不会向直播间发言。
- **WebSocket 认证修复（2.1.2）**：匿名认证消息必须同时携带 `buvid` 字段。此前 `uid=0` 且 URL 不带 `buvid` 时，部分直播间只推送进场/热度等事件、几乎不推 `DANMU_MSG`，导致软件自己的事件流也看不到弹幕。已用用户所在房间对比修正前后的原始命令流确认：补充 `buvid` 后开始收到 `DANMU_MSG`。
- **协议实现**：16 字节大端 Bilibili 直播包协议、zlib 嵌套包（认证时请求 protover=2）、心跳 op2；`INTERACT_WORD_V2` 的 `data.pb` 使用轻量 protobuf 解析，兼容旧版 `INTERACT_WORD`、`DANMU_MSG`、`SEND_GIFT`、`GUARD_BUY`、`SUPER_CHAT_MESSAGE`。
- **事件开关**：弹幕、礼物、舰长/提督/总督、醒目留言、进场欢迎、关注、分享可分别开关。
- **过滤与冷却**：关键词屏蔽（逗号或换行分隔）、正则过滤、原文字数上限（40/80/120/200）、同一用户冷却（0/3/5/10/30/60 秒）、全局发送间隔（2/3/5/10 秒防刷屏；VRChat 聊天框有约 1.5 秒的隐形软限制，低于 2 秒可能被静默忽略，因此 2.1.2 起移除 1 秒选项并自动把旧设置迁移为 2 秒）、重复弹幕去重窗口（0–120 秒）；发送队列上限 50 条，队列满会记录“已丢弃”及原因。队列支持优先级：弹幕、礼物、舰长、醒目留言优先于进场/关注/分享，队列满时低优先级事件先让位。
- **播报模板**：弹幕、礼物/舰长、醒目留言、进场/关注/分享四类模板可编辑，支持变量 `{user}`、`{text}`、`{original}`、`{gift}`、`{count}`、`{price}`、`{action}`、`{kind}`；自动压为单行，超过 VRChat 聊天框限制（144 字符 / 9 行）会自动截断并记录。
- **翻译**：可开关“翻译弹幕与醒目留言”，复用“翻译”页的 API 和目标语言；只翻译包含中文的文本，带内存缓存，失败时回退原文并计入“翻译失败”。
- **状态可视化**：显示直播间标题/开播状态/热度、连接状态、收到/已发送/已过滤/已忽略/队列/翻译失败/丢弃数量，以及最近 12 条实时事件（原始内容、最终发送文本、过滤或失败原因）。
- **聊天框防冲突**：默认“连接时暂停其他定时播报”，会暂停正在运行的报时/硬件/网络/位置发送；断开后不会自动恢复，需要在对应页面重新启动（可在直播设置中关闭此行为）。
- **非官方接口说明**：哔哩哔哩直播接口并非官方开放平台接口，可能触发风控或调整字段，届时会显示错误并按退避自动重连；不支持需要登录才能查看的受限直播间，也不使用 Cookie。
- **已验证**：使用真实公开直播间验证了匿名获取直播间信息、WBI 签名、弹幕服务器连接、鉴权成功和实际收到弹幕/进场事件；`DANMU_MSG`、礼物、舰长、醒目留言、`INTERACT_WORD_V2` protobuf 解析、模板、截断、WBI 与 zlib 包解析由自动化测试覆盖。

![直播页](docs/gui-live.png)

### VR HUD（SteamVR 头显浮窗 · 实验性功能）

VR HUD 已从侧边栏移入 **设置 → 实验性功能 → 打开实验性功能**。因为尚未在真实头显中完成实机验证，它暂不作为正式功能，页面顶部会显示实验性提示，并可点击“返回设置”。它通过 SteamVR OpenVR Overlay 把信息直接显示在 VR 头显视野中，不需要切回桌面：

- **显示内容**：时间与日期、硬件状态（CPU / 温度 / 频率 / GPU / 显存 / 内存）、网络状态（VRChat 延迟 / Ping / 上下行速度）、最近一次翻译译文。
- **显示位置**：视野右下、视野左上、视野底部居中；浮窗始终朝向视野并跟随头部移动，约每秒刷新。
- **页内预览**：主窗口里显示深色 HUD 的等比例预览；切换显示内容或位置后可立即查看。
- **启动 / 停止**：点击“启动 VR HUD”后主程序启动独立 helper `VRClocusVRHud.exe` 并传入状态文件；停止、退出 VRClocus 或关闭主程序时会自动清理浮窗与 helper 进程。
- **SteamVR 要求**：需要已安装并运行 SteamVR，并连接支持 OpenVR 的头显（如 Valve Index、HTC Vive、Meta Quest Link 等）。没有 SteamVR / 头显时会显示中文说明和底层错误详情，不会崩溃。
- **只读与隐私**：HUD 只读取本机已采集的时间、硬件、网络和翻译结果，并通过 OpenVR 渲染浮窗；不会截屏、读取键鼠或修改 VRChat。
- **实现**：`vr/VRClocusVRHud.cpp` 使用 OpenVR SDK（`vr/third_party/openvr/`，BSD 风格许可证）创建 Overlay；状态文件为 `%APPDATA%\VRClocus\vr_hud_state.txt`，由 Flutter 端约每秒更新，helper 用 GDI+ 渲染成 PNG 后提交为 Overlay 纹理。
- **注意事项**：HUD 依赖 SteamVR，未安装 SteamVR 时只可查看主界面预览。开发机当前未安装 SteamVR，因此已验证 helper 编译、HUD 预览图渲染、无 SteamVR 时的友好错误提示和 Flutter 设置/预览测试；实际头显内的 SteamVR Overlay 需要在安装并运行 SteamVR 的机器上确认。

![VR HUD 页面](docs/gui-vr-hud.png)

![设置中的实验性功能入口](docs/gui-settings-experimental.png)

![SteamVR HUD 渲染图](docs/vr-hud-overlay.png)

### 设置页

侧边栏底部新增“设置”页，集中放置全局工具：

![设置页](docs/gui-settings.png)

- **检查更新**：手动点击“检查更新”，读取 `https://api.github.com/repos/tomatoOyster/VRClocus/releases/latest` 的最新 Release，并和当前版本比较。发现新版本时会显示版本号、名称、发布日期和更新说明摘要，可以点击“查看 Release 详情”在应用内查看完整更新说明，或“打开发布页下载”跳到 GitHub Release 页面；不会自动下载或强制升级。请求失败、超时、GitHub API 限流都会显示错误信息。
- **设置备份**：点击“导出设置”会打开 Windows 保存文件对话框，将当前全部设置导出为 JSON；点击“导入设置”选择一个备份 JSON，校验后替换设置并重新加载界面。备份包含 API Key、手动坐标、翻译历史和常用语等敏感内容，页面会明确提示妥善保管。
- **翻译历史 / 常用语收藏**：翻译成功后自动记录原文、译文、目标语言、翻译服务和时间（最多保留 200 条，优先保留收藏）。设置页可以打开“翻译历史与常用语”对话框，按“全部 / 常用语”筛选、点击星标收藏、删除单条、清空历史（收藏保留）；点击“使用这条”会把原文带入翻译输入框，并切到该条记录的目标语言。
- 翻译历史和收藏保存在本机设置文件中，也会包含在设置备份里。

### 关于页

侧边栏底部新增“关于”页面，集中显示软件介绍、作者、项目链接、开源许可和版本信息。

![关于页](docs/gui-about.png)

- 明确说明 VRClocus 完全免费、开源，没有付费版或内购。
- 作者：`Zavier(无线电喵，BA3RZL)`；页面底部显示 `Copyright © Zavier(无线电喵，BA3RZL)`。
- 项目 GitHub：`https://github.com/tomatoOyster/VRClocus`；官网：`https://hfsdr.cn`。两个链接都可点击打开默认浏览器，并提供“复制链接”按钮。
- 开源许可：**CC BY-NC 4.0**（Attribution-NonCommercial 4.0 International），允许非商业用途的分享与改编，要求保留作者署名并注明来源；仓库根目录提供完整的 `LICENSE` 文件，关于页可以打开 CC 官方许可页面。
- 当前版本号从程序版本自动读取并显示，不需要单独维护。
- 页面还说明可以在 GitHub 提交 Issue / Pull Request，欢迎 Star 支持，并感谢使用和反馈。

### 设置保存

界面会自动把设置保存到 `%APPDATA%\VRClocus\settings.json`，关闭并重新打开 VRClocus 后自动恢复：

- 报时：刷新间隔和单位、主时区、时间精度、显示日期 / UTC 开关。
- 硬件：刷新间隔和单位、全部显示内容开关（含 CPU 频率、温度、GPU 占用、显存占用、容量明细、线程数、运行时间、换行显示）、消息前缀和后缀。
- 网络：刷新间隔和单位、延迟检测目标、全部显示内容开关、换行显示、消息前缀和后缀。
- 位置：位置来源（Windows 定位 / 手动坐标）、刷新间隔和单位、输出格式、小数位、显示系统精度开关、换行显示、消息前缀和后缀、手动纬度/经度。
- 翻译：翻译 API、目标语言、百度 App ID/密钥、各 AI 服务（含“其他AI”）的 API Key、API 地址、模型和自定义 AI 系统提示词。
- 共享的 VRChat OSC 地址和端口。
- 上次停留的页面（报时 / 硬件 / 网络 / 翻译 / 位置 / 设置 / 关于）。
- 只恢复设置，不恢复发送状态：重启后仍从“已停止”开始，需要手动点击“开始报时”或“开始发送”。
- 设置文件缺失或损坏时会回退到默认值；单个字段无效时只回退该字段。

### 界面结构

| 文件 | 职责 |
| --- | --- |
| `gui/lib/main.dart` | Flutter 入口。 |
| `gui/lib/src/app.dart` | 应用主题与根组件。 |
| `gui/lib/src/clock_home_page.dart` | 主界面：预览、开始/停止、设置面板与错误提示。 |
| `gui/lib/src/time_zone_picker_dialog.dart` | 可搜索的时区选择对话框。 |
| `gui/lib/src/clock_runner.dart` | 与界面解耦的定时发送控制器，可在测试中注入时钟、主机解析和发送函数。 |
| `gui/lib/src/hardware_sampler.dart` | Win32/PDH FFI 硬件采样器（CPU、温度、内存、磁盘、GPU 占用与显存）、硬件快照和 144 字符摘要生成。 |
| `gui/lib/src/hardware_runner.dart` | 硬件消息的定时发送控制器，支持立即发送、停止与失败重试。 |
| `gui/lib/src/network_sampler.dart` | 网络采样：网卡与 IPv4 选择、ICMP 延迟、PDH 网络吞吐和网络摘要生成。 |
| `gui/lib/src/network_runner.dart` | 网络状态消息的定时发送控制器，支持立即发送、停止与失败重试。 |
| `gui/lib/src/location_sampler.dart` | 位置快照、坐标格式化和消息生成；通过本机辅助程序读取 Windows 定位。 |
| `gui/lib/src/location_runner.dart` | 位置消息的异步定时发送控制器，支持立即发送、停止与失败重试。 |
| `location/VRClocusLocation.cs` | Windows Geolocator 原生辅助程序（`VRClocusLocation.exe`），返回 JSON 经纬度、系统精度和来源。 |
| `filedialog/FileDialog.cs` | 原生 Windows 保存 / 打开文件对话框辅助程序（`VRClocusFileDialog.exe`）。 |
| `gui/lib/src/translation_service.dart` | 翻译服务：Google、百度、OpenAI、DeepSeek、MiniMax 请求与解析，AI 系统提示词。 |
| `gui/lib/src/translation_dialog.dart` | 应用内输入/翻译/发送对话框。 |
| `gui/lib/src/translation_history.dart` | 翻译历史 / 常用语数据模型、JSON 解析和收藏状态。 |
| `gui/lib/src/translation_history_dialog.dart` | 翻译历史与常用语列表对话框（筛选、收藏、删除、复用）。 |
| `gui/lib/src/settings_backup.dart` | 设置导出/导入路径选择（调用系统文件对话框）。 |
| `gui/lib/src/update_service.dart` | GitHub 最新 Release 读取、版本比较和更新错误处理。 |
| `gui/lib/src/floating_bridge.dart` | 主程序与独立悬浮卡片之间的本机 loopback 桥接、随机 token 和消息校验。 |
| `floating/FloatingCard.cs` | 独立的 WinForms 悬浮翻译卡片（无边框、始终置顶、可拖动、仅显示输入/翻译/发送与结果）。 |
| `gui/lib/src/app_settings.dart` | 设置模型、JSON 序列化、字段校验和 `%APPDATA%\VRClocus\settings.json` 文件存储。 |
| `gui/lib/src/external_links.dart` | 使用默认浏览器打开项目/许可链接，以及写入系统剪贴板。 |
| `gui/lib/src/design.dart` | 颜色和基础视觉常量。 |

### 安装程序结构

安装程序不依赖 Inno Setup、NSIS 或管理员权限，使用 Windows 自带的 .NET Framework 编译器构建：

| 文件 | 职责 |
| --- | --- |
| `installer/Installer.cs` | 安装界面、默认目录 `D:\VRClocus`、目录选择、解压内嵌 payload、快捷方式和卸载登记。 |
| `installer/Uninstaller.cs` | 卸载确认界面、按安装清单删除文件、移除快捷方式/注册信息并清理安装目录。 |
| `installer/Common.cs` | 安装器和卸载器共用的产品信息、快捷方式与注册表逻辑。 |
| `installer/build.ps1` | 把 GUI Release、卸载器和 payload 打包编译成单个 `dist\VRClocus_Setup_2.1.2.exe`。 |
| `installer/app.manifest` | `asInvoker` 权限声明、Windows 兼容性和 DPI 感知。 |

重新生成安装程序（在仓库根目录执行）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\installer\build.ps1
```

详细说明见 [installer/README.md](installer/README.md)。

## 使用前准备

1. 启动 VRChat，在 Action Menu 中打开 `Options → OSC → Enabled`。
2. 确认自己的聊天框显示已开启，否则可能只能在别人视角里看到消息。
3. GUI 和 CLI 默认都发送到 `127.0.0.1:9000`。如果 VRChat 使用自定义的 OSC 端口，请在界面中修改“VRChat OSC”地址/端口，或在 CLI 中传入 `--host`、`--port`。

不启动 VRChat 也可以检查消息格式：

```powershell
dart run bin/vrc_clock.dart --dry-run --once
```

## CLI 模式

原来的一体化 CLI 仍然保留，纯 Dart 实现，不依赖 Flutter 运行时。默认启动后立即发送一次报时，随后每秒刷新，进程持续运行，直到按 `Ctrl+C` 停止。

### 默认输出

```text
2026-12-20 | UTC 04:45:21 | UTC+8 12:45:21
```

- 默认主时区为 `UTC+8`，开头的日期是**主时区的日历日期**，后面依次是 UTC 时间和主时区时间。
- 同一条消息里的所有字段来自同一个时刻，不会出现 UTC 和主时区跨秒不一致。
- 默认使用 24 小时制并精确到秒；在 UTC+8 的凌晨，UTC 时间可能属于前一天。
- 默认整条消息是 42 个 ASCII 字符，低于 VRChat 聊天框的 144 字符上限。
- OSC 地址为 `/chatbox/input`，参数为 `[消息文本, true, false]`：立即显示，不播放提示音。

运行时的终端输出示例：

```text
开始持续报时：每 1s 刷新一次，按 Ctrl+C 停止。
时间消息：2026-12-20 | UTC 04:45:21 | UTC+8 12:45:21
已通过 OSC 发送到 127.0.0.1:9000。
时间消息：2026-12-20 | UTC 04:45:22 | UTC+8 12:45:22
...
已停止。
```

### 运行 CLI

需要 Dart SDK `^3.13.0`（开发和验证使用 Dart `3.14.3`）。

```powershell
dart pub get
dart run bin/vrc_clock.dart
```

默认会持续运行；按 `Ctrl+C` 优雅停止。也可以把当前目录安装为全局命令：

```powershell
dart pub global activate --source path .
vrc_clock
```

如果提示找不到 `vrc_clock`，请把 Dart 的 Pub Cache `bin` 目录加入 `PATH`。

编译为独立可执行文件：

```powershell
dart compile exe bin/vrc_clock.dart -o build/vrc_clock.exe
.\build\vrc_clock.exe
```

在 Linux 或 macOS 上使用同样的命令并去掉 `.exe` 后缀即可。

### 命令行选项

| 选项 | 默认值 | 说明 |
| --- | --- | --- |
| `-h`, `--help` | — | 显示帮助信息。 |
| `--version` | — | 显示版本号。 |
| `-i`, `--interval <duration>` | `1s` | 刷新间隔：正整数加 `s`、`m` 或 `h`，例如 `30s`、`5m`、`1h`。最长 365 天。 |
| `--timezone <zone>` | `UTC+8` | 主时区：IANA 名称、固定 UTC 偏移，或 `local`。 |
| `--[no-]utc` | 显示 | 是否额外显示 UTC 时间；隐藏用 `--no-utc`。 |
| `--[no-]date` | 显示 | 是否显示主时区日期；隐藏用 `--no-date`。 |
| `--precision <level>` | `second` | 精度：`second`、`minute`、`hour` 或 `date`（只显示日期）。 |
| `--host <address>` | `127.0.0.1` | VRChat 的 OSC 目标地址；支持 IP 地址或主机名，主机名解析时优先使用 IPv4。 |
| `--port <port>` | `9000` | VRChat 的 OSC 输入端口，范围 `1`–`65535`。 |
| `--once` | 关闭 | 只发送（或打印）一次后退出，可用于脚本或预览。 |
| `--dry-run` | 关闭 | 不解析主机、不发送 UDP 数据包，只把消息打印到终端；默认仍按间隔持续打印。 |

### 刷新间隔

- 默认 `1s`：启动时立即发送第一次，之后每秒重新取当前时刻并发送。
- 间隔从进程启动时起算，不保证对齐整秒或整分边界。
- 支持的单位只有秒（`s`）、分钟（`m`）和小时（`h`）；例如 `--interval 10s`、`--interval 5m`、`--interval 1h`。
- 默认不会在第一次发送后退出。`--once` 才会只执行一次。
- 运行期间如果主机解析或 UDP 发送失败，会在标准错误输出 `发送失败：…（下个周期重试）`，下个周期继续尝试，不会因此退出。
- 按 `Ctrl+C` 后停止定时器，等待正在进行的发送完成，打印 `已停止。`，正常退出（退出码 `0`）。`--once` 发送失败时退出码为 `1`；参数错误为 `64`。

VRChat 没有为聊天框更新提供回执，频繁更新的限流行为也可能随版本变化。如果默认每秒刷新时发现聊天框没有稳定更新，可以先把间隔调大，例如 `--interval 5s`。

### 时区

`--timezone` 支持：

- IANA 时区名称：例如 `Asia/Shanghai`、`America/New_York`、`Europe/London`。CLI 使用 `timezone` 包内置的 IANA 时区数据库，会按日期正确处理夏令时。
- 固定偏移：例如 `UTC+8`、`UTC-5`、`UTC+5:30`、`+8`、`GMT-05:00`。分钟范围是 `00`–`59`，总偏移范围是 `UTC-12:00` 到 `UTC+14:00`。
- `UTC`、`GMT`、`Z`：等价于 UTC 偏移 `0`，消息中统一显示为 `UTC`。
- `local`：跟随操作系统当前本地时区，消息中的标签为 `Local`。

消息里的时间字段会带上主时区的名称或规范偏移，例如选择 `Asia/Shanghai` 时输出 `Asia/Shanghai 12:45:21`，选择 `UTC+8` 时输出 `UTC+8 12:45:21`。日期取自主时区在那一刻的日历日期。

### 显示日期、UTC 和精度

默认三者都开启：日期、单独的 UTC 时间字段、秒精度。组合示例：

| 参数 | 默认时刻下的消息示例 |
| --- | --- |
| 无额外参数 | `2026-12-20 \| UTC 04:45:21 \| UTC+8 12:45:21` |
| `--no-utc` | `2026-12-20 \| UTC+8 12:45:21` |
| `--no-date` | `UTC 04:45:21 \| UTC+8 12:45:21` |
| `--no-utc --no-date` | `UTC+8 12:45:21` |
| `--precision minute` | `2026-12-20 \| UTC 04:45 \| UTC+8 12:45` |
| `--precision hour` | `2026-12-20 \| UTC 04 \| UTC+8 12` |
| `--precision date` | `2026-12-20` |
| `--timezone Asia/Tokyo --no-utc --no-date --precision minute` | `Asia/Tokyo 13:45` |

说明：

- `--precision` 同时作用于 UTC 字段和主时区时间字段；`--precision date` 只输出主时区的日期，不输出任何时间字段，因此不能和 `--no-date` 一起用（会返回参数错误 `64`）。
- 如果主时区本身选为 `UTC`，默认只显示一个 UTC 字段，不会重复显示 `UTC ... | UTC ...`。此时 `--no-utc` 也不会隐藏作为主时钟的 UTC 时间。
- `--no-date` 只隐藏日期，不影响时间字段；时间字段始终保留主时区，因此消息不会为空。

### 常用示例

```powershell
# 默认：立即发送，之后每秒刷新，Ctrl+C 停止
.\build\vrc_clock.exe

# 每 5 分钟刷新，主时区为上海，不显示 UTC，精确到分钟
.\build\vrc_clock.exe --interval 5m --timezone Asia/Shanghai --no-utc --precision minute

# 自定义固定偏移
.\build\vrc_clock.exe --timezone UTC-5:30 --interval 30s

# 只显示时间，不显示日期，也不显示 UTC
.\build\vrc_clock.exe --no-date --no-utc

# 只显示主时区的小时（例如 UTC+8 12）
.\build\vrc_clock.exe --no-date --no-utc --precision hour

# 只显示日期；先打印一次预览，不发送也不持续运行
.\build\vrc_clock.exe --timezone Asia/Tokyo --precision date --once --dry-run

# 使用系统本地时区
.\build\vrc_clock.exe --timezone local --interval 1m

# 自定义 VRChat OSC 端口
.\build\vrc_clock.exe --host 127.0.0.1 --port 9100
```

## 关于“已发送”

OSC 使用 UDP，没有回执，VRChat 也不会通过该协议确认聊天框是否显示了文字。因此界面中的发送次数或终端里的“已通过 OSC 发送”只表示数据包已经交给操作系统，并不保证 VRChat 已显示。

如果聊天框没有出现文字，请依次检查：

- VRChat 是否正在运行，Action Menu 中的 OSC 是否已启用；
- GUI 的 OSC 地址/端口（或 CLI 的 `--host` 和 `--port`）是否与 VRChat 的 OSC 配置一致，默认是 `127.0.0.1:9000`；
- 自己的聊天框显示是否已开启；
- 使用的精度/显示选项是否把内容隐藏了（GUI 直接看预览，CLI 可用 `--dry-run --once`）；
- 若发送到另一台机器，防火墙是否允许对应的 UDP 端口。

## 核心库与扩展边界

核心逻辑不依赖命令行或 Flutter 界面，CLI 和 GUI 共用：

| 文件 | 职责 |
| --- | --- |
| `lib/src/clock_message.dart` | 纯函数 `formatClockMessage` 和 `ClockPrecision`：同一个时刻 + 显示选项 → 一条聊天框文本。 |
| `lib/src/clock_time_zone.dart` | `ClockTimeZone`：IANA 时区、固定偏移、系统本地时区、参数解析与时区列表。 |
| `lib/src/refresh_interval.dart` | `parseRefreshInterval` / `formatRefreshInterval`：刷新间隔的解析和显示。 |
| `lib/src/osc_message.dart` | 自包含的 OSC 1.0 编码器，支持字符串与布尔参数。 |
| `lib/src/vrchat_chatbox_client.dart` | 通过 UDP 向 `/chatbox/input` 发送消息，负责长度校验与“立即显示、不响铃”参数。 |
| `lib/src/cli_runner.dart` | CLI 参数解析、终端输出、持续刷新循环、停止信号和错误重试。 |
| `lib/vrc_clock.dart` | 核心库的统一导出入口。 |
| `gui/` | Flutter Windows 桌面界面及其控制器、测试和平台工程。 |

## 开发与测试

CLI 与核心库：

```powershell
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze
dart test
```

GUI：

```powershell
cd gui
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

当前共 174 个自动化测试：核心库与 CLI 63 个、GUI 111 个。覆盖时间换算与跨日边界、固定偏移与 IANA 时区（含夏令时）、日期/UTC/精度组合、刷新间隔、OSC 字节布局、真实本机 UDP 数据报收发、CLI 持续循环与停止/重试，以及 GUI 的报时预览/开始停止/时区选择/输入校验，还有硬件采样（真实 Win32 读取、`CallNtPowerInformation` CPU 频率、PDH GPU 占用与显存、PDH 热区温度）、硬件摘要格式与 144 字符截断、CPU 占用/频率、温度、GPU 占用/显存等独立开关、温度为空时省略、换行时温度合并到 CPU 行、容量/线程/运行时间等自定义项、单行/换行格式、前后缀、硬件定时发送/立即发送。位置部分覆盖经纬度格式化、1～6 位小数、方向/数字格式、系统精度、换行/前后缀、消息截断、原生定位辅助程序读取、异步定时发送与失败重试、位置页读取/发送、手动坐标校验和设置持久化。网络部分覆盖真实本机网卡/IP/ICMP 延迟/PDH 上下行速度读取、网络消息的单行/多行格式与开关、前缀/后缀、速率单位换算、IPv4 目标校验，以及网络发送、多页面互斥和网络设置重启恢复。翻译部分覆盖 Google/百度/OpenAI/DeepSeek/MiniMax/其他AI 请求构造与响应解析、`/models` 模型自动获取 URL 推导与列表解析、无 API Key 获取模型且不发送 Authorization 头、百度签名、AI 系统提示词、自定义地址和模型、错误提示、缺少翻译 API Key 校验、应用内翻译并发送、仅翻译后复用结果、其他AI 空字段配置与获取模型、翻译设置预填与重启恢复，以及简体中文 locale 和发送按钮字体回退。悬浮卡片部分覆盖本机 loopback 桥接的 token 校验、翻译请求、发送请求、超长拒绝和响应封装。关于页部分覆盖作者信息、开源许可文案、版本显示、GitHub / 官网链接内容、打开链接回调、复制链接和页面持久化。翻译体验部分覆盖自定义 AI 系统提示词（含 `{target}` 替换、默认提示词与恢复默认）、提示词持久化、翻译对话框输入计数、清空、复制译文与超限提示。哔哩哔哩直播部分覆盖直播间号/链接解析、WBI 签名、zlib 与明文包解码、`INTERACT_WORD_V2` protobuf 解析、弹幕/礼物/舰长/醒目留言事件解析、模板与 144 字符/9 行截断、显示开关与设置持久化、直播间号校验；并已用真实公开直播间验证匿名连接和实际事件接收。VR HUD 部分覆盖深色 HUD 等比例预览、位置保存和“从设置进入实验性功能”的导航；helper 的 GDI+ 预览渲染和无 SteamVR 时的状态提示已单独验证。设置页部分覆盖 GitHub 最新 Release 解析与版本比较、发布详情和错误提示、设置导出/导入及重载、翻译历史自动记录与去重、收藏/删除/清空、常用语复用。设置部分覆盖默认值（换行默认开启、温度默认开启）、JSON 保存/读取、缺失或损坏文件回退、无效字段过滤、旧设置文件缺少新字段时默认显示，以及报时/硬件/网络/翻译/位置/关于设置重启恢复。

最近一次验证：`dart analyze`、`flutter analyze` 均无问题；63 个核心/CLI 测试与 111 个 GUI 测试全部通过。Flutter Windows Release 构建并启动后，已确认主程序启动时**不会**自动产生 `VRClocusFloat.exe` 进程；只有点击“翻译”页面的“打开悬浮卡片”按钮后，才出现独立的原生窗口（DPI-aware，在 150% 缩放下为 525×282 像素，文字清晰、始终置顶、可拖动）。卡片只有一个输入框和“仅翻译”“翻译并发送”两个按钮，目标语言与所有设置都在主界面。实际在该卡片中输入“你好 VRChat”，通过本机临时模拟的 OpenAI 兼容 API 完成翻译并发送，卡片显示“已翻译并发送到 VRChat。”；测试使用临时本地模拟 API 和测试端口，之后已恢复原有设置。模型列表自动获取、无 API Key 获取模型列表并省略 Authorization 头、其他AI 填写 API 地址后获取模型、Google/百度/OpenAI/DeepSeek/MiniMax/其他AI 的请求格式、签名、系统提示词和解析均通过模拟 HTTP 响应测试；未使用真实的外部 API Key，也没有在 VRChat 客户端内确认最终显示效果。真实 `WindowsHardwareSource` 采样在本机通过 PDH `Thermal Zone Information` 计数器读到 27.85°C（ACPI 热区），默认摘要第一行显示 `CPU x% | Temp 28C`，温度合并到 CPU 行，全部显示选项仍为 9 行；无传感器的机器显示“-- / 传感器不可用”并在消息中省略温度。位置页在实际启动的界面中点击“读取位置”，通过 `VRClocusLocation.exe` / Windows `Geolocator` 成功读取本机定位（WiFi 来源，系统精度 ±123m），界面和消息预览正确显示结果；该真实定位未写入文档，文档截图使用示例坐标。手动坐标读取、坐标校验、1～6 位小数、格式切换、精度开关、换行、前后缀和发送到测试 OSC 接收器均有自动化测试。硬件页、网络页、位置页的实时/按需读取、多页面互斥、设置保存和重启恢复继续通过测试。关于页已在真实界面中打开核对：作者、CC BY-NC 4.0 说明、GitHub/官网链接、复制按钮、版本 v1.2.0 与版权行均正常显示；链接打开与复制回调通过测试。设置页已在真实界面中打开：检查更新成功读取 GitHub 最新 Release 并显示“当前已是最新版本”，Release 详情窗口可显示完整更新说明；“导出设置”会弹出原生 Windows 保存对话框并成功写出 JSON。设置导入并重载、更新错误提示、翻译历史写入/收藏/筛选/删除/常用语复用由自动化测试覆盖。翻译设置页新增的 AI 系统提示词输入框与“恢复默认”按钮、更新后的翻译对话框（原文计数/清空、复制译文、进度状态）已在真实界面中打开检查；自定义提示词的 `{target}` 替换、默认提示词回退和对话框操作由自动化测试覆盖。界面已固定 `zh-CN` locale，并为“开始发送”“立即发送”等按钮设置简体中文字体回退顺序；按钮文字源码均为简体中文，重启后仍正常显示。安装程序实测正常，当前安装已升级为 `D:\VRClocus` 下的 `VRClocus.exe` `1.2.0`，并包含 `VRClocusFloat.exe` 与 `VRClocusLocation.exe`。

## 参考

- [Flutter/Dart timezone package](https://pub.dev/packages/timezone)
- [VRChat OSC Overview](https://docs.vrchat.com/docs/osc-overview)
- [VRChat OSC as a Remote Control System](https://docs.vrchat.com/docs/osc-as-a-remote-control-system)
