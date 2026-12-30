# ChatNest UI

时隔半年我又开始仿官端了，oai比a社的前端好做太多了，看哭了……喜欢的话点点star吧感恩……


以下内容全是6.3 Astra写的我根本没看，如果有什么问题责任在codex我会找他的（


ChatNest 是一个受 ChatGPT iOS 交互启发的聊天界面实验。你可以只用前端，也可以选择带自托管服务的完整版本。

| 想怎么用 | 选择哪个分支 |
| --- | --- |
| 体验界面、手势和示例对话，或自己接后端 | [`main` · iOS 和 Web 前端](https://github.com/ugui3u/ChatNest-UI/tree/main)，离线演示无需密钥 |
| 用自己的模型聊天 | [`harness` · 前端和自托管服务](https://github.com/ugui3u/ChatNest-UI/tree/harness)，一次下载就有配套的 iOS、Web 和服务端源码 |

**Harness 是可选的。** 它负责调用模型、组装对话上下文和返回流式回复。用完整版本时，只需下载 `harness` 分支并配置模型，无需另外下载或合并 `main`。公开网页版始终使用示例回复。

**推荐原生版** · iPhone 用户可以按下方步骤运行 UIKit 和 SwiftUI 编写的 [iOS 版](#运行-ios-原生版)。

**Android 用户**可以[直接打开网页版](https://ugui3u.github.io/ChatNest-UI/)，无需安装 APK。其他手机和桌面浏览器也可以使用。[网页源码和运行说明](web/)

**iOS 17+** · **Swift** · **[MIT](LICENSE)** · [操作指南](Docs/Guide.md) · [免责声明与第三方声明](DISCLAIMER.md)

> **独立非官方项目。** 默认演示使用本地示例，连接模型服务后由所选模型生成回复。ChatNest 与 OpenAI 无隶属或合作关系，未获其认可或赞助。
>
> An independent chat interface with an offline demo and an optional self-hosted model service. Unaffiliated with OpenAI. [English disclaimer](DISCLAIMER.md#english)

<p align="center">
  <img src="Docs/chat.jpg" width="30%" alt="消息中的引用、列表与 Swift 代码块">
  <img src="Docs/menu.jpg" width="30%" alt="侧栏长按后浮出的聊天预览及操作菜单">
  <img src="Docs/dark.jpg" width="30%" alt="深色模式下的工具卡片">
</p>

## 可选 · 用自己的模型聊天

[下载完整版本 ZIP](https://github.com/ugui3u/ChatNest-UI/archive/refs/heads/harness.zip) 并解压。已经用 Git 克隆仓库的用户可以运行 `git fetch origin`，再运行 `git switch harness`。

以本机 Ollama 为例，安装 Node.js 22+，启动 Ollama 并准备好 `qwen3:4b`。在包含 `harness/` 目录的仓库根目录运行以下命令。Mac 上也可以双击 `Start ChatNest.command`。

```sh
node harness/server.mjs
```

- **Web**　打开 [Harness 提供的本机网页](http://127.0.0.1:8787/)，发送第一条消息。
- **iOS**　模拟器里打开「更多 → 设置 → 模型服务」，点「连接并使用」。iPhone 真机需要能从手机访问的 HTTPS 服务。
- **其他模型和功能**　模型配置、联网搜索、生图、听写和设置同步见 [Harness 使用说明](https://github.com/ugui3u/ChatNest-UI/blob/harness/harness/README.md)。可用功能取决于模型和服务配置。

## 运行 iOS 原生版

在 Mac 上安装完整版 Xcode 和一个 iOS 17 或更高版本的 iPhone 模拟器运行时。项目用 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 生成工程。在仓库根目录运行以下命令。

```sh
brew install xcodegen
xcodegen generate
open ChatNest.xcodeproj
```

在 Xcode 选择 **ChatNest** 方案和一个 iPhone 模拟器，按 **⌘R**。如果只看到硬件键盘输入，请在模拟器的键盘菜单里断开硬件键盘。运行应用无需安装 Python 或下载参考素材。

工程配置在 [project.yml](project.yml)。添加文件或调整构建设置后，重新运行 `xcodegen generate`。直接打开 `Package.swift` 只能运行核心逻辑和部分测试。

## 体验离线演示

输入 `/search-demo` 看一遍搜索过程。点「思考了 …s」打开过程记录，再点「已搜索 … 个网站」和「再显示 … 个」。这个演示无需密钥，真实联网配置见 [Harness 搜索说明](https://github.com/ugui3u/ChatNest-UI/blob/harness/harness/README.md#搜索过程和引用)。

| 操作 | 可以观察到什么 |
| --- | --- |
| 发送一条消息，再试试 `/long` | 「正在思考」的文字流光、逐段浮现的回复。生成时向上翻阅，再点箭头回到末尾。 |
| 点输入框右侧的麦克风 | 连接私有服务后可用 OpenAI 云端听写。点 × 取消，点 ■ 回填草稿，点 ↑ 转写并发送。 |
| 长按回复正文，拖动选区，点「询问 ChatNest」 | 引文出现在输入框中，后面可以直接接着写。 |
| 在回复下点「…」 | 以这条回复为止的历史创建分支，或携带原引文和附件重试。 |
| 在聊天页右滑打开侧栏，长按「周末观星」和「引用示例」 | 前者预览助手资料，后者预览聊天内容。可置顶、重命名或归档会话。 |
| 在侧栏点放大镜，搜索 `Swift` 或 `Orion` | 正文匹配和关键词高亮。切换到页面、图像或文档，预览内置示例。 |
| 打开 Kernel，再切换到「更多」 | 试用独立助手对话、附件预览、工具排序、置顶和新建项目。 |
| 打开设置里的「自定义 ChatGPT」 | 编辑示例记忆、切换语气、管理本地插件列表。 |
| 发送 `/error` | 查看失败状态和重试入口。 |

离线时，模型、推理档位、记忆和插件用于演示界面，不会改变模拟回复。登录、订阅和语音通话仍为界面演示。更多手势和各入口的可用范围见[操作指南](Docs/Guide.md)。

## 数据留在哪里

- **离线演示**　示例会话、临时项目和附件预览只在内存中保留。
- **连接模型后**　iOS 把会话保存在应用沙盒，Web 使用浏览器本地存储。当前对话、昵称、行为和启用的普通记忆会发送给自托管服务，模型会收到选中的上下文。详见[数据说明](https://github.com/ugui3u/ChatNest-UI/blob/harness/harness/README.md#连接与数据)。
- **本机与同步**　iOS 使用 `UserDefaults` 缓存偏好。开启私有服务的偏好同步后，全局指令、项目设置与资料正文、人格预设及记忆设置在服务端保留最近 20 版。听写音频经私有服务实时发送至 OpenAI，取消不会撤回已发出的音频。请用虚构数据体验，避免输入密钥或敏感资料。
- **由你主动触发**　离线 Kernel 只保留图片预览或文件名。连接支持附件的服务后，发送消息会把照片压缩图或文件提取的文字交给服务和模型。备份包含这些资料，请保存在私人位置。复制或分享时，内容会交给系统剪贴板或你选择的分享目标。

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
