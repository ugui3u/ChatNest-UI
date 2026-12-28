# ChatNest · iOS + Web

时隔半年我又开始仿官端了，oai比a社的前端好做太多了，看哭了……喜欢的话点点star吧感恩……


以下内容全是6.3 Astra写的我根本没看，如果有什么问题责任在codex我会找他的（


ChatNest 是一个受 ChatGPT iOS 交互启发的聊天界面实验。两个版本都无需账号、API Key 或后端。

**推荐原生版** · iPhone 用户可以按下方步骤运行 UIKit 和 SwiftUI 编写的 [iOS 版](#运行-ios-原生版)。

**Android 用户**可以[直接打开网页版](https://ugui3u.github.io/ChatNest-iOS/)，无需安装 APK。其他手机和桌面浏览器也可以使用。[网页源码和运行说明](web/)

**iOS 17+** · **Swift** · **[MIT](LICENSE)** · [操作指南](Docs/Guide.md) · [免责声明与第三方声明](DISCLAIMER.md)

> **独立非官方项目。** 所有回复均由本地示例生成。ChatNest 与 OpenAI 无隶属或合作关系，未获其认可或赞助。
>
> An independent, offline iOS chat UI demo with simulated replies. Unaffiliated with OpenAI. [English disclaimer](DISCLAIMER.md#english)

<p align="center">
  <img src="Docs/chat.jpg" width="30%" alt="消息中的引用、列表与 Swift 代码块">
  <img src="Docs/menu.jpg" width="30%" alt="侧栏长按后浮出的聊天预览及操作菜单">
  <img src="Docs/dark.jpg" width="30%" alt="深色模式下的工具卡片">
</p>

## 运行 iOS 原生版

在 Mac 上安装完整版 Xcode 和一个 iOS 17 或更高版本的 iPhone 模拟器运行时。项目用 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 生成工程。在仓库根目录运行以下命令。

```sh
brew install xcodegen
xcodegen generate
open ChatNest.xcodeproj
```

在 Xcode 选择 **ChatNest** 方案和一个 iPhone 模拟器，按 **⌘R**。如果只看到硬件键盘输入，请在模拟器的键盘菜单里断开硬件键盘。运行应用无需安装 Python 或下载参考素材。

工程配置在 [project.yml](project.yml)。添加文件或调整构建设置后，重新运行 `xcodegen generate`。直接打开 `Package.swift` 只能运行核心逻辑和部分测试。

## 先试这几步

| 操作 | 可以观察到什么 |
| --- | --- |
| 发送一条消息，再试试 `/long` | 「正在思考」的文字流光、逐段浮现的回复。生成时向上翻阅，再点箭头回到末尾。 |
| 在回复下方点「更多操作 → 引用」 | 输入框和发送后的气泡均显示可读的摘录。代码里的星号会保留。 |
| 从左缘滑出侧栏，长按「周末观星」和「引用示例」 | 前者预览助手资料，后者预览聊天内容。可置顶、重命名或归档会话。 |
| 在侧栏点放大镜，搜索 `Swift` 或 `Orion` | 正文匹配和关键词高亮。切换到页面、图像或文档，预览内置示例。 |
| 打开 Kernel，再切换到「更多」 | 试用独立助手对话、附件预览、工具排序、置顶和新建项目。 |
| 打开设置里的「自定义 ChatGPT」 | 编辑示例记忆、切换语气、管理本地插件列表。 |
| 发送 `/error` | 查看失败状态和重试入口。 |

模型、推理档位、记忆和插件用于演示界面，不会改变模拟回复。登录、订阅、语音通话和云端服务均未接入。更多手势和各入口的可用范围见[操作指南](Docs/Guide.md)。

## 数据留在哪里

- **仅在内存中**　会话、草稿、临时项目和 Kernel 附件预览。重新启动应用后恢复示例会话。
- **留在设备上**　昵称、头像、主题、工具顺序、行为偏好、记忆及插件列表写入应用的 `UserDefaults`。请用虚构数据体验，避免输入密钥或敏感资料。
- **由你主动触发**　Kernel 可通过系统选择器读取所选照片并生成缩略图，文件仅保留名称。应用不将这些内容上传至模型服务。复制或分享时，内容会交给系统剪贴板或你选择的分享目标。

## 从源码看交互

| 想了解的部分 | 入口 |
| --- | --- |
| 本地回复、取消与会话切换 | [服务和会话状态](Core/Chat.swift) · [示例内容](Core/Samples.swift) · [启动注入](App/Main.swift) |
| 键盘跟随、多行输入和阅读位置 | [ChatController](App/ChatController.swift) · [Composer](App/Composer.swift) |
| 流式排版与引用 | [StreamText](App/StreamText.swift) · [RevealTrail](Core/RevealTrail.swift) · [ReplyExcerpt](App/ReplyExcerpt.swift) |
| 长按预览、全文搜索 | [HistoryPreview](App/HistoryPreview.swift) · [HistorySearch](App/HistorySearch.swift) · [SearchCatalog](App/SearchCatalog.swift) |
| Kernel、工具和设置 | [Workspace](App/Workspace.swift) · [ToolGrid](App/ToolGrid.swift) · [Preferences](App/Preferences.swift) |

## 运行测试

在 Xcode 中按 **⌘U** 运行应用单元测试和 UI 测试。只验证 Swift 核心逻辑时，用完整版 Xcode 的 Swift 工具链在根目录运行 `swift test`。

可选的 Python 脚本会检查工程配置和 Swift 语法，并运行核心测试及图片比较工具的自测。建议使用 Python 3.11 或更高版本。

```sh
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r Tools/requirements.txt
python Tools/check.py
```

如需批量运行模拟器测试并导出截图，先用 `xcrun simctl list devices available` 确认设备名称，再运行下面的命令。可用已安装设备的名称或 UDID 替换示例值。`--no-compare` 会跳过外部参考图比对，保留交互测试及截图导出。

```sh
python Tools/accept.py --device "iPhone 16 Pro" --no-compare
```

提交问题时请附上复现步骤和设备型号。原生版请注明 iOS 与 Xcode 版本，网页版请注明系统和浏览器版本。分享截图或日志前，请移除个人信息。请勿提交私人录屏、签名文件、凭据或构建产物。

## 许可与致谢

ChatNest 的原创代码和文档按 [MIT License](LICENSE) 发布，允许修改、分发及商业使用。分发副本或实质性部分时，请保留版权和许可声明。

部分界面图标取自 [OpenAI Apps SDK UI](https://github.com/openai/apps-sdk-ui)，其[原始许可](App/OpenAI-Icons-LICENSE.txt)随附。商标和品牌使用另有规则，详见[免责声明与第三方声明](DISCLAIMER.md)。
