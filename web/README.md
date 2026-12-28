# ChatNest Web

**推荐原生版** · iPhone 用户建议优先体验 [ChatNest iOS](https://github.com/ugui3u/ChatNest-iOS)。

网页版主要为 Android 用户提供，也支持其他手机和桌面浏览器。[直接打开网页版](https://ugui3u.github.io/ChatNest-iOS/)，无需安装 APK。

ChatNest Web 沿用原生版的示例数据与图形，支持聊天、引用、全屏搜索、Kernel、工具和偏好设置。手机浏览器使用实际可视区域，宽屏显示 402 × 874 的预览，纵向空间不足时缩短。桌面预览的状态栏只作装饰。

**独立非官方项目，与 OpenAI 无隶属或赞助关系。** 回复来自本地示例。模型切换和推理档位仅展示交互效果。没有登录、付费、语音通话、云端插件或在线推理服务。

## 打开

下载并解压整个仓库后，可直接打开 `web/index.html`。页面无需安装依赖，无需 API Key。单文件版 `ChatNest-Web.html` 包含全部脚本、样式和界面图标，可单独保存到电脑。

## 操作

- 点击观星卡片或输入内容。电脑上 Enter 发送，Shift + Enter 换行。手机键盘可换行，蓝色箭头发送。点模型名称调整六档推理，再点名称可切换模型。
- 发送 `/long` 查看长回复，生成时可向上滚动、回到末尾或停止。发送 `/error` 体验失败状态。回复下的省略号可引用和重新生成。
- 左上角点菜单或从左缘向右滑，长按会话预览，鼠标可右键。点击底部搜索，输入 Swift 匹配正文，输入 Orion 试用页面、图像与文档预览。向左滑收起侧栏，电脑上可按 Esc 返回。
- 打开 Kernel，点击头像改名。照片由浏览器生成小图，文件只显示名称。主聊天中的附件菜单只展示入口。
- 在「更多」长按或右键工具卡片，可置顶或拖动排序。进入设置可切换外观、改昵称与头像、增删记忆、调整语气、管理本地插件。行为编辑需要点右上角对勾保存。

对话、临时项目和附件仅在内存中。昵称、助手名称、记忆、语气与工具偏好使用当前浏览器的 localStorage。关闭本地存储时这些偏好只保留在本次页面打开期间。请勿输入真实密钥或敏感资料。复制、系统分享、文件选择和朗读由浏览器及系统提供，可用性取决于平台。

## 构建与离线模式

先进入仓库的 `web/` 目录，再用 Python 3.9 或以上版本运行以下命令。单独下载网页版源码包时，在解压后的网页目录运行即可。

```sh
python3 build.py
python3 -m http.server 8080 --bind 127.0.0.1 --directory dist/site
```

访问 [本机预览](http://127.0.0.1:8080/)。构建脚本还生成单文件版和源码压缩包。部署时可把 `dist/site/` 内容放入 HTTPS 静态站点的根目录或子目录。首次在线打开并完成缓存后，支持 Service Worker 的浏览器可离线刷新。可在支持的手机浏览器中使用「添加到主屏幕」。直接打开本地 HTML 无需 Service Worker。

可选自动检查依赖 Playwright，构建后在独立 Python 环境运行。

```sh
python -m pip install playwright
python -m playwright install chromium webkit
python smoke_test.py
```

## 许可与声明

本项目的原创代码按 [MIT](LICENSE) 发布。页面图形来自 ChatNest iOS，含 52 个转换自 [OpenAI Apps SDK UI](https://github.com/openai/apps-sdk-ui/tree/0f00143c7a639906f1621fe58e1b6be7b5bea46d/src/components/Icon/svg) 的图标，保留[上游 MIT 声明](OpenAI-Icons-LICENSE.txt)。另有原生版的工具图形和从绘图指令移植的矢量路径。名称、标志和商标归相应权利人所有，软件许可不授予第三方商标权。不得将本项目描述为官方产品。相关声明亦可在应用设置的「关于」中查看。
