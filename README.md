![UMX iPad Lighting Console · 场景、色轮与推杆功能示意图](docs/ipad-console.svg)

# UMX 展厅灯光控台 · iPad

**[仅限非商业使用 · Noncommercial use only](LICENSE)**<br>
原版和改版均禁止商用，包括商业展厅运营、收费演出、客户交付和付费服务。

讲解开始前，在总控页选择「迎宾全亮」。进入演示环节，切换灯膜预设、调整光效速度，再为大屏选择画面。需要遮光时，可以按左右分区控制窗帘，也可以单独调节其中一扇。

这个仓库包含 **iPadOS 17+ 原生 SwiftUI 客户端**。现场控制依赖独立部署的主控服务、展厅网关和 Home Assistant。封面为功能示意图，仓库不含真实展厅模型、设备凭据或服务端程序。

[编译与演示](#编译与演示) · [设备连接](#设备连接) · [可选资源](#可选资源) · [源码导航](#源码导航)

## 控台能做什么

| 区域 | 操作 |
| --- | --- |
| 展厅总控 | 选择快捷场景、控制开场秀进度、联动调色。提供本地模型时可查看 3D 预览 |
| 灯膜与大屏 | 预览 MADRIX 光效，调节亮度、流速和 RGBW 色彩，选择 Resolume Arena 素材 |
| 激光、筒灯与烟雾 | 按设备分组选择造型与颜色，控制射灯变焦、雾量和低风 |
| 智能窗帘 | 查看 Home Assistant 返回的状态，按左右分区或单扇控制 |
| AI 语音控制 | 使用中文语音或文字与网关交互，查看定时任务和执行记录 |
| 工程调试 | 配置连接、检查设备状态、查看原始按键矩阵与编辑按键 |

## 编译与演示

在 macOS 上使用安装了 iOS SDK 的 Xcode。打开 [ExhibitionLightControl.xcodeproj](ExhibitionLightControl.xcodeproj)，选择同名方案和 iPad 模拟器。也可以在仓库根目录执行以下命令，只编译，不启动应用。

```sh
xcodebuild -project ExhibitionLightControl.xcodeproj \
  -scheme ExhibitionLightControl -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath ./DerivedData CODE_SIGNING_ALLOWED=NO build
```

> [!IMPORTANT]
> 首次体验请使用与现场设备隔离的测试网络。应用启动时会尝试连接已保存的主控，并可能自动发现局域网服务。进入「工程调试与连接」→「连接与硬件诊断」→ **DEMO MODE** 查看模拟数据。若 Home Assistant 已在线，演示模式会保留其连接。

安装到自己的 iPad 时，在 Xcode 中设置签名团队和可用的 Bundle ID。局域网连接、麦克风和语音识别需要相应的系统权限。

## 设备连接

在「连接与硬件诊断」中配置服务。首次编译默认使用本机回环地址作为主控地址，网关地址留空。已保存在 iPad 上的设置优先。

| 服务 | 客户端如何连接 |
| --- | --- |
| 主控服务器 | 输入主机与端口，点击 **SAVE & CONNECT**。默认端口 `8338`，通过 HTTP 和 WebSocket 同步状态 |
| 统一网关 | 填写网关 URL。通过 `/events` 订阅状态，按网关能力控制灯光、影像和 AI 助手 |
| Home Assistant | 在应用内配置服务地址和访问令牌，用于窗帘控制与状态回读。不要将令牌提交到 Git |

现场操作前分别确认主控、网关与窗帘连接状态。网关离线时，部分控制会回退到主控直连。启用真实设备前请核对现场配接和权限。

## 可选资源

直接克隆即可编译。要为自己的环境配置默认地址或模型，在仓库根目录将 [Local.example.xcconfig](Local.example.xcconfig) 复制为 `Local.xcconfig`，再修改本地副本。

- **连接参数**　`UMX_CONSOLE_HOST` 和 `UMX_GATEWAY_HOST` 只填主机名或 IP。网关默认使用 HTTP 端口 `8090`。配置会写入应用包，切勿在此保存密钥。
- **3D 展厅**　如有适配的模型，将文件放在 `ExhibitionLightControl/HallModel.usdz`，并在本地配置中设置 `CONSOLE_EXCLUDED_RESOURCES = HomeAssistantLocal.plist`。重新构建后，总控页会显示 3D 卡片。材质命名和绑定规则见 [HallLive3DView.swift](ExhibitionLightControl/Views/HallLive3DView.swift)。
- **隐私**　Git 忽略本地配置、USDZ 文件、Home Assistant 本地配置和签名文件。分享构建产物前仍需核对包内资源。

## 源码导航

| 想了解的功能 | 入口 |
| --- | --- |
| 导航、主题和设备面板 | [主界面](ExhibitionLightControl/Views/MainConsoleView.swift) · [主题](ExhibitionLightControl/Theme/ConsoleTheme.swift) · [设备面板](ExhibitionLightControl/Views/HardwareDeviceView.swift) |
| 状态同步与指令分发 | [状态管理](ExhibitionLightControl/Services/ConsoleStore.swift) · [主控 API](ExhibitionLightControl/Services/ConsoleAPIClient.swift) · [网关客户端](ExhibitionLightControl/Services/ShowroomGatewayClient.swift) |
| 灯光与画面 | [调色器](ExhibitionLightControl/Views/UMXColorPickerView.swift) · [动态预览](ExhibitionLightControl/Views/ShowroomEffectPreviews.swift) |
| 智能窗帘与语音 | [窗帘服务](ExhibitionLightControl/Services/HomeAssistantService.swift) · [语音识别](ExhibitionLightControl/Services/SpeechRecognizer.swift) · [AI 助手](ExhibitionLightControl/Views/AIAssistantView.swift) |

相关项目 [UMX AI Show Studio](https://github.com/ferzat0918/UMX-AI-Show-Studio) 负责整曲灯光编程、渲染和播放。两个工程独立构建。
