enum Samples {
    static let markdown = """
        **可以从一小片夜空开始。** 先找一个光线较暗、视野开阔的地方，再让眼睛慢慢适应。

        ### 今晚的观测清单
        - 带上星图和笔记本
        - 找到 *北极星*，记下方向
        - 用 Night Mode 拍一张照片

        > 星图上的距离通常用角度表示，别忘了记录时间。

        1. 先辨认最亮的几颗星
        2. 再连接出熟悉的图案

        ---

        用 `Swift` 保存记录也很方便。

        ```swift
        let stars = ["Vega", "Altair"]
        for star in stars {
            print(star)
        }
        ```

        如果有云，可以只记录肉眼看到的 **颜色** 和 *亮度*。
        """
    static let long = (1...6).map { "## 观测笔记 · 第" + String($0) + "晚\n\n" + markdown }.joined(separator: "\n\n")
    static var threads: [ThreadRecord] {
        let names = [
            "周末观星", "夜空笔记", "引用示例", "雨天散步", "阳台上的薄荷", "海边的相册", "山间小路", "周末早餐", "手冲咖啡", "城市速写", "阅读记录", "春季旅行", "风的声音",
            "日落时刻",
        ]
        return names.enumerated().map { i, name in
            let rows: [Message]
            switch i {
            case 0: rows = [Message(.user, "第一次看星星，该做哪些准备？"), Message(.assistant, markdown)]
            case 1: rows = [Message(.user, "能给我一份完整的观测记录吗？"), Message(.assistant, long)]
            case 2:
                rows = [
                    Message(.user, "今晚从哪里开始？"), Message(.assistant, markdown),
                    Message(.user, "接下来呢？", quote: "先在地图上标出观测的位置和方向。"),
                    Message(.assistant, "等到天色暗下来。\n\n找一颗明亮的星，记下它的位置和颜色，再标好方向。"),
                ]
            default:
                rows = [Message(.user, "给「" + name + "」想一句简短的开场白。"), Message(.assistant, "今天，留一点时间，看看身边那些容易被错过的小事。")]
            }
            return ThreadRecord(
                title: name, messages: rows, pinned: i == 0,
                assistantSummary: i == 0 ? "一起认识星座，根据天气和地点，安排适合周末的观星计划。" : nil)
        }
    }
}
