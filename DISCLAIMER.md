# 免责声明与第三方声明

[返回 README](README.md) · [English](#english)

## 项目身份

ChatNest 是独立开发的 iOS 和网页聊天项目，参考了 ChatGPT 的部分交互设计。它与 OpenAI 及界面中提及的其他服务商均无隶属或合作关系，未获其赞助、认证或认可。请勿将本项目或其衍生版本描述为这些服务商的官方产品。

## 演示范围与数据

离线演示使用本地示例数据与预设回复。自托管模式将对话、偏好和启用的普通记忆发送给配置的服务，所选模型可能由第三方提供，使用前请了解其数据处理和费用。界面中的订阅、账户和插件状态不授予服务权限或付费权益。

部分资料和偏好会保存在设备上。请避免输入密码、密钥或敏感资料。复制、系统分享和系统文件选择可能涉及其他应用或系统服务。数据处理细节见 [README](README.md)。

## 许可与品牌

- 原创代码和文档按 [MIT 许可证](LICENSE) 提供，允许商业使用。软件按现状提供，不作任何保证。许可条件、担保排除和责任限制以许可证原文为准。本说明不增加额外的软件许可条件。
- [OpenAIIcons.xcassets](App/OpenAIIcons.xcassets) 中的 52 个图标来自 [OpenAI Apps SDK UI 的指定版本](https://github.com/openai/apps-sdk-ui/tree/0f00143c7a639906f1621fe58e1b6be7b5bea46d/src/components/Icon/svg)。已将 TSX 转为 SVG 并设置显示尺寸，保留原始路径和 viewBox。版权归 OpenAI 所有，适用随附的 [MIT 许可和版权声明](App/OpenAI-Icons-LICENSE.txt)。再分发时请按相应许可证保留声明。
- [搜索示例中的网站图标](web/src/SiteIcons.json)通过 Google S2 图标服务取得，用于标识对应网站，权利归各自权利人。模型服务设置中的额外图标加载默认关闭，开启后会将未内置图标的网站域名发送给 Google。
- OpenAI、ChatGPT、Codex 及其他产品名称、商标和标志归各自权利人所有。[工具和插件示意图](App/ToolArt.xcassets)中也有可识别的品牌元素。代码许可不授予第三方商标权，重新绘制图形也不代表已获得品牌授权。发布衍生版本前，请检查名称、图标和宣传材料的使用条件，参阅 [OpenAI 品牌指南](https://openai.com/brand/)及其他相关权利人的规则。

如对某项素材或署名有疑问，请通过项目托管平台联系维护者，提供具体文件路径、相关权利说明和建议的处理方式，方便核查并更正或移除相关内容。请勿在公开讨论中上传身份证明等敏感材料。

## English

**Independent project.** ChatNest is an independent iOS and web project inspired by interactions in ChatGPT. It is unaffiliated with OpenAI and the other providers shown in the demo. None of them sponsor, certify or endorse this project. Please avoid presenting it or a fork as an official product.

**Data and services.** The offline demo uses sample replies. In connected mode, the configured service processes messages, preferences and enabled non-health memories. Relevant context may be sent to external model providers. Provider fees and data policies may apply. Account, subscription and plugin previews confer no service access. Some settings and profile data persist on the device. Avoid entering secrets or sensitive information. Clipboard, sharing and file selection can involve other apps or system services.

**License.** Original code and documentation are available under the [MIT License](LICENSE), including for commercial use. The software is provided as is. See the license for the full warranty disclaimer and limitation of liability. This notice adds no conditions to the license.

**Third-party assets.** The 52 icons in [OpenAIIcons.xcassets](App/OpenAIIcons.xcassets) come from [OpenAI Apps SDK UI](https://github.com/openai/apps-sdk-ui/tree/0f00143c7a639906f1621fe58e1b6be7b5bea46d/src/components/Icon/svg), copyright 2025 OpenAI. We converted TSX to SVG and set display sizes while retaining the original paths and viewBox values. Keep the [upstream MIT notice](App/OpenAI-Icons-LICENSE.txt) as required by its terms.

[Website icons](web/src/SiteIcons.json) in the search demo were obtained via Google S2 to identify the corresponding sites and belong to their respective owners. Optional remote icon loading sends domain names to Google and defaults to off.

**Branding.** OpenAI, ChatGPT, Codex and other names, marks and logos belong to their respective owners. Some [tool and plugin illustrations](App/ToolArt.xcassets) also depict recognizable brands. Neither a software license nor a redrawn illustration grants rights to third-party trademarks. Review the [OpenAI brand guidelines](https://openai.com/brand/) and other applicable brand terms before distributing or promoting a derivative.

**Rights inquiries.** Contact the maintainer through the repository host with the file path, the rights concerned and the requested correction or removal. Please keep sensitive documents out of public discussions.
