const examples = {
  "reply": "**可以从一小片夜空开始。** 先找一个光线较暗、视野开阔的地方，再让眼睛慢慢适应。\n\n### 今晚的观测清单\n- 带上星图和笔记本\n- 找到 *北极星*，记下方向\n- 用 Night Mode 拍一张照片\n\n> 星图上的距离通常用角度表示，别忘了记录时间。\n\n1. 先辨认最亮的几颗星\n2. 再连接出熟悉的图案\n\n---\n\n用 `Swift` 保存记录也很方便。\n\n```swift\nlet stars = [\"Vega\", \"Altair\"]\nfor star in stars {\n    print(star)\n}\n```\n\n如果有云，可以只记录肉眼看到的 **颜色** 和 *亮度*。",
  "titles": [
    "周末观星",
    "夜空笔记",
    "引用示例",
    "雨天散步",
    "阳台上的薄荷",
    "海边的相册",
    "山间小路",
    "周末早餐",
    "手冲咖啡",
    "城市速写",
    "阅读记录",
    "春季旅行",
    "风的声音",
    "日落时刻"
  ],
  "kernel": [
    [
      false,
      "下午好。今晚要不要把观星计划接着做完？"
    ],
    [
      true,
      "好呀！"
    ],
    [
      false,
      "那就先选好位置。🌙"
    ],
    [
      false,
      "找一个视野开阔、没有路灯直射的地方。刚到时，给眼睛一点时间适应黑暗。"
    ],
    [
      false,
      "带上星图、手电筒和一件外套。看星图的时候可以把屏幕亮度调低，先从熟悉的星座开始，再慢慢找那些暗一点的星。\n\n遇到多云的天气，也可以把云缝里看见的几颗亮星画下来。"
    ],
    [
      true,
      "那我应该从哪一颗开始找呢？"
    ],
    [
      false,
      "可以试试北极星。先认出北斗七星，找到勺口的两颗星。✨"
    ],
    [
      true,
      "我找到啦"
    ],
    [
      false,
      "好！沿着勺口的方向往外看。"
    ],
    [
      false,
      "把两颗星之间的距离想成一把小尺子，沿着这条线往外量五次，附近那颗亮星就是北极星。\n\n把它的位置记下来，过一会儿再看看，其他星星都在慢慢绕着它转。🌌"
    ]
  ],
  "tones": [
    "默认",
    "专业可靠",
    "亲和友善",
    "直言不讳",
    "天马行空",
    "高效务实",
    "吐槽达人"
  ],
  "notes": [
    {
      "text": "周末喜欢观星。每次出发前，会先看云量和月相，选一块视野开阔、远离路灯的地方。",
      "health": false
    },
    {
      "text": "正在做一本手写的夜空观察册。每页记录当天的时间、观测地点、天气和看见的星座，还会在右下角画一张简单的星图。希望年底能按季节把这些笔记装订起来。",
      "health": false
    },
    {
      "text": "喜欢用短段落读说明。碰到不熟悉的术语，先用一句话解释，再举例。",
      "health": false
    },
    {
      "text": "最近在阳台上种了薄荷和迷迭香。浇水之前会先检查花盆里的土是不是已经干了。",
      "health": false
    },
    {
      "text": "希望周末有时间散步和伸展，户外活动之间留一点休息时间。",
      "health": true
    },
    {
      "text": "在学用手机拍夜景，希望练习长曝光和构图。做拍摄计划时带上三脚架和充电宝。",
      "health": false
    },
    {
      "text": "喜欢手冲咖啡，偏爱带一点果香的浅烘豆。记录配方时用克和毫升。",
      "health": false
    },
    {
      "text": "旅行计划以步行和公共交通为主。喜欢沿河的小路、旧书店和自然博物馆。",
      "health": false
    }
  ],
  "installed": [
    "日出",
    "画板",
    "财务",
    "GitHub",
    "Gmail",
    "Google Drive",
    "Google Calendar",
    "相册",
    "笔记",
    "地图",
    "词典",
    "音乐",
    "翻译",
    "天气",
    "计算器",
    "阅读"
  ],
  "instructions": [
    "请用中文回答，先给我一个简短的结论，再说明原因。\n\n介绍星座时，可以举一个容易在夜空里找到的例子。",
    "帮我整理观星计划时，先确认日期、地点和天气。\n\n把需要带的东西列出来，提醒我检查电池和保暖衣物。"
  ]
};
const licenses="MIT License\n\nCopyright (c) 2026 ChatNest contributors\n\nPermission is hereby granted, free of charge, to any person obtaining a copy of\nthis software and associated documentation files (the \u201cSoftware\u201d), to deal in\nthe Software without restriction, including without limitation the rights to\nuse, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of\nthe Software, and to permit persons to whom the Software is furnished to do so,\nsubject to the following conditions:\n\nThe above copyright notice and this permission notice shall be included in all\ncopies or substantial portions of the Software.\n\nTHE SOFTWARE IS PROVIDED \u201cAS IS\u201d, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR\nIMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,\nFITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE\nAUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER\nLIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,\nOUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE\nSOFTWARE.\n\nCopyright 2025 OpenAI\n\nPermission is hereby granted, free of charge, to any person obtaining a copy of\nthis software and associated documentation files (the \u201cSoftware\u201d), to deal in\nthe Software without restriction, including without limitation the rights to\nuse, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of\nthe Software, and to permit persons to whom the Software is furnished to do so,\nsubject to the following conditions:\n\nThe above copyright notice and this permission notice shall be included in all\ncopies or substantial portions of the Software.\n\nTHE SOFTWARE IS PROVIDED \u201cAS IS\u201d, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR\nIMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,\nFITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE\nAUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER\nLIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,\nOUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE\nSOFTWARE.\n";
