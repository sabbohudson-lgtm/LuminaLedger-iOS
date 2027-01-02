import Foundation
import UIKit
import Vision

struct ParsedSmartBookkeeping {
    var txType: TransactionType
    var amountCents: Int64
    var matchedCategory: Category?
    var matchedAccount: Account?
    var occurredAtMs: Int64
    var dateLabel: String
    var note: String
    var isReimbursable: Bool
    var excludeFromStats: Bool
}

/// iOS 专属：本地一句话智能记账解析引擎 + Vision 截屏金额 OCR 引擎
enum SmartBookkeepingParser {

    // MARK: - Sentence Parsing (Arabic + Chinese Numerals + Dynamic User Custom Categories)

    static func parse(
        sentence rawSentence: String,
        categories: [Category],
        accounts: [Account]
    ) -> ParsedSmartBookkeeping {
        let trimmed = rawSentence.trimmingCharacters(in: .whitespacesAndNewlines)
        var working = trimmed

        // 1. 标记检测（待报销 / 不入账）
        let isReimbursable = working.contains("待报销") || working.contains("报销")
        let excludeFromStats = working.contains("不入账") || working.contains("不计入") || working.contains("不计收支")

        // 2. 日期解析（先提取并移除日期数字，防止把「12月5日」误识别为金额）
        let (dateObj, dateLabel, afterDateStrip) = extractDate(from: working)
        working = afterDateStrip

        // 3. 金额解析（阿拉伯数字优先，其次中文大写/口语数字如「二十元」「三十五块五」「一百二」）
        let (amountCents, afterAmountStrip) = extractAmountCents(from: working)

        // 4. 收支类型判定
        let txType = detectTransactionType(from: trimmed)

        // 5. 动态匹配用户自定义分类（优先命中用户实际分类名，其次语义映射至用户启用的分类）
        let matchedCategory = matchUserCategory(
            sentence: trimmed,
            txType: txType,
            categories: categories
        )

        // 6. 账户匹配
        let matchedAccount = matchUserAccount(sentence: trimmed, accounts: accounts)

        // 7. 生成干净备注
        let cleanNote = buildCleanNote(original: trimmed, stripped: afterAmountStrip, categoryName: matchedCategory?.name)

        return ParsedSmartBookkeeping(
            txType: txType,
            amountCents: amountCents,
            matchedCategory: matchedCategory,
            matchedAccount: matchedAccount,
            occurredAtMs: LuminaFormat.occurredAtMs(forDate: dateObj),
            dateLabel: dateLabel,
            note: cleanNote,
            isReimbursable: isReimbursable,
            excludeFromStats: excludeFromStats
        )
    }

    private static func extractDate(from text: String) -> (Date, String, String) {
        let cal = Calendar.current
        let now = Date()
        var out = text

        if out.contains("大前天") {
            let d = cal.date(byAdding: .day, value: -3, to: now) ?? now
            out = out.replacingOccurrences(of: "大前天", with: " ")
            return (d, "大前天", out)
        }
        if out.contains("前天") {
            let d = cal.date(byAdding: .day, value: -2, to: now) ?? now
            out = out.replacingOccurrences(of: "前天", with: " ")
            return (d, "前天", out)
        }
        if out.contains("昨天") || out.contains("昨日") {
            let d = cal.date(byAdding: .day, value: -1, to: now) ?? now
            out = out.replacingOccurrences(of: "昨天", with: " ").replacingOccurrences(of: "昨日", with: " ")
            return (d, "昨天", out)
        }
        if out.contains("今天") || out.contains("今日") {
            out = out.replacingOccurrences(of: "今天", with: " ").replacingOccurrences(of: "今日", with: " ")
            return (now, "今天", out)
        }

        // X月X日 / X月X号
        if let regex = try? NSRegularExpression(pattern: "(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*[日号]?") {
            let ns = out as NSString
            if let m = regex.firstMatch(in: out, range: NSRange(location: 0, length: ns.length)),
               m.numberOfRanges >= 3,
               let month = Int(ns.substring(with: m.range(at: 1))),
               let day = Int(ns.substring(with: m.range(at: 2))),
               (1...12).contains(month), (1...31).contains(day) {
                let year = cal.component(.year, from: now)
                let d = LuminaFormat.dateForYmd(year: year, month: month, day: day)
                let cleaned = ns.replacingCharacters(in: m.range, with: " ")
                return (d, "\(month)月\(day)日", cleaned)
            }
        }
        return (now, "今天", out)
    }

    private static func extractAmountCents(from text: String) -> (Int64, String) {
        // 0) 语音识别常见口语混合数字：如「18块5」「35块5毛」「20块半」「12元8角5分」
        if let mixedRegex = try? NSRegularExpression(pattern: "([0-9]+)\\s*[元块圆]\\s*([0-9半])(?:[毛角]?\\s*([0-9])分?)?") {
            let ns = text as NSString
            let matches = mixedRegex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            if let match = matches.last, match.numberOfRanges >= 3,
               let intPart = Double(ns.substring(with: match.range(at: 1))) {
                let d1Str = ns.substring(with: match.range(at: 2))
                var val = intPart
                if d1Str == "半" {
                    val += 0.5
                } else if let d1 = Double(d1Str) {
                    val += d1 * 0.1
                    if match.numberOfRanges >= 4 && match.range(at: 3).location != NSNotFound,
                       let d2 = Double(ns.substring(with: match.range(at: 3))) {
                        val += d2 * 0.01
                    }
                }
                if val > 0 && val < 10_000_000 {
                    let cleaned = ns.replacingCharacters(in: match.range, with: " ")
                    return (Int64((val * 100.0).rounded()), cleaned)
                }
            }
        }

        // 1) 优先匹配带货币/单位的阿拉伯数字，例如 ¥20.5 / 20元 / 35.8块钱 / 20
        let arabicPatterns = [
            "[¥￥]\\s*([0-9]+(?:\\.[0-9]{1,2})?)",
            "([0-9]+(?:\\.[0-9]{1,2})?)\\s*[元块圆]钱?",
            "([0-9]+(?:\\.[0-9]{1,2})?)"
        ]
        for pattern in arabicPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let ns = text as NSString
                let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
                if let match = matches.last, match.numberOfRanges >= 2 {
                    let numStr = ns.substring(with: match.range(at: 1))
                    if let val = Double(numStr), val > 0, val < 10_000_000 {
                        let cleaned = ns.replacingCharacters(in: match.range, with: " ")
                        return (Int64((val * 100.0).rounded()), cleaned)
                    }
                }
            }
        }

        // 2) 中文数字匹配（如 二十元、三十五块五、一百二、两百八十块钱、十五块半、八块八毛）
        let cnPattern = "([零〇一二两三四五六七八九十百千万点\\.]+(?:[元块圆]钱?[零〇一二两三四五六七八九半毛角分]*)?|[零〇一二两三四五六七八九十百千万]+(?:[元块圆]钱?))"
        if let regex = try? NSRegularExpression(pattern: cnPattern) {
            let ns = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            for match in matches.reversed() {
                let token = ns.substring(with: match.range)
                if let val = parseChineseNumber(token), val > 0 {
                    let cleaned = ns.replacingCharacters(in: match.range, with: " ")
                    return (Int64((val * 100.0).rounded()), cleaned)
                }
            }
        }
        return (0, text)
    }

    static func parseChineseNumber(_ raw: String) -> Double? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return nil }

        // 拆分「块/元/圆」前后，例如「三十五块五」-> 35 + 0.5；「十五块半」-> 15.5
        for sep in ["块", "元", "圆"] {
            if let range = s.range(of: sep) {
                let intPartStr = String(s[..<range.lowerBound])
                let fracPartStr = String(s[range.upperBound...])
                guard let intVal = parseChineseIntegerOrDecimal(intPartStr) else { return nil }
                if fracPartStr.isEmpty { return intVal }
                if fracPartStr.contains("半") { return intVal + 0.5 }
                let digits = extractChineseDigitsOnly(fracPartStr)
                if digits.isEmpty { return intVal }
                if fracPartStr.contains("分") && !fracPartStr.contains("毛") && !fracPartStr.contains("角") {
                    return intVal + Double(digits[0]) * 0.01
                }
                var frac = Double(digits[0]) * 0.1
                if digits.count >= 2 { frac += Double(digits[1]) * 0.01 }
                return intVal + frac
            }
        }
        return parseChineseIntegerOrDecimal(s)
    }

    private static func extractChineseDigitsOnly(_ s: String) -> [Int] {
        let map: [Character: Int] = ["零": 0, "〇": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9]
        return s.compactMap { map[$0] }
    }

    private static func parseChineseIntegerOrDecimal(_ s: String) -> Double? {
        let parts = s.components(separatedBy: CharacterSet(charactersIn: "点."))
        guard let head = parts.first, !head.isEmpty else { return nil }
        guard let intVal = parseChineseInteger(head) else { return nil }
        if parts.count >= 2 {
            let tailDigits = extractChineseDigitsOnly(parts[1])
            var frac = 0.0
            var mul = 0.1
            for d in tailDigits.prefix(2) {
                frac += Double(d) * mul
                mul *= 0.1
            }
            return Double(intVal) + frac
        }
        return Double(intVal)
    }

    private static func parseChineseInteger(_ s: String) -> Int? {
        let digitMap: [Character: Int] = ["零": 0, "〇": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9]
        let unitMap: [Character: Int] = ["十": 10, "百": 100, "千": 1000, "万": 10000]

        var total = 0
        var section = 0
        var currentNum: Int? = nil
        var lastUnit = 1
        var sawAny = false

        for ch in s {
            if let d = digitMap[ch] {
                sawAny = true
                currentNum = d
            } else if let u = unitMap[ch] {
                sawAny = true
                if u == 10000 {
                    section += (currentNum ?? 0)
                    if section == 0 { section = 1 }
                    total += section * 10000
                    section = 0
                    currentNum = nil
                    lastUnit = 10000
                } else {
                    let v = currentNum ?? 1
                    section += v * u
                    currentNum = nil
                    lastUnit = u
                }
            } else {
                return nil
            }
        }
        guard sawAny else { return nil }

        // 口语省略尾单位：如「一百二」= 120、「两千五」= 2500、「三万二」= 32000
        if let trailing = currentNum {
            if !s.contains("零") && !s.contains("〇") && lastUnit >= 100 {
                section += trailing * (lastUnit / 10)
            } else {
                section += trailing
            }
        }
        let result = total + section
        return result > 0 ? result : nil
    }

    private static func detectTransactionType(from text: String) -> TransactionType {
        let incomeKeywords = [
            "工资", "薪水", "薪资", "发薪", "奖金", "年终奖", "绩效", "收入", "收款", "进账",
            "退款", "返现", "兼职", "副业", "分红", "利息", "收益", "卖闲置", "闲鱼卖出",
            "中奖", "收到", "赚了", "稿费", "补贴", "津贴", "报销到账"
        ]
        if incomeKeywords.contains(where: { text.contains($0) }) {
            return .income
        }
        return .expense
    }

    private static func matchUserCategory(
        sentence: String,
        txType: TransactionType,
        categories: [Category]
    ) -> Category? {
        let kindStr = txType.rawValue
        let enabled = categories.filter { $0.enabled && $0.kind == kindStr }
        let pool = enabled.isEmpty ? categories.filter { $0.kind == kindStr } : enabled
        guard !pool.isEmpty else { return categories.first }

        let lower = sentence.lowercased()

        // 1. 最高优先级：直接命中用户自定义分类完整名称（按名字长短倒序，防止短词截胡长词）
        let nonOther = pool.filter { !$0.isOtherCategory }.sorted { $0.name.count > $1.name.count }
        for cat in nonOther {
            let n = cat.name.trimmingCharacters(in: .whitespaces).lowercased()
            if !n.isEmpty && lower.contains(n) {
                return cat
            }
        }

        // 2. 二级匹配：2字词干匹配用户自定义分类名（例如分类叫「餐饮美食」，句子含「美食」或「餐饮」）
        for cat in nonOther {
            let chars = Array(cat.name.lowercased())
            if chars.count >= 2 {
                for i in 0...(chars.count - 2) {
                    let sub = String(chars[i..<(i + 2)])
                    if lower.contains(sub) {
                        return cat
                    }
                }
            }
        }

        // 3. 三级语义词典 -> 映射到用户实际存在的分类（尊重用户改名/自定义分类）
        let semanticGroups: [(keywords: [String], catHints: [String], iconHints: [String])] = [
            (
                ["奶茶", "咖啡", "霸王茶姬", "喜茶", "奈雪", "茶百道", "瑞幸", "星巴克", "库迪", "古茗", "蜜雪", "柠檬茶", "饮品", "果茶", "拿铁", "美式", "喝茶"],
                ["奶茶", "饮品", "茶饮", "咖啡", "饮料", "零食", "餐饮", "饮食", "美食"],
                ["local_cafe", "restaurant"]
            ),
            (
                ["吃饭", "早餐", "早饭", "午餐", "午饭", "晚餐", "晚饭", "夜宵", "宵夜", "聚餐", "外卖", "美团", "饿了么", "火锅", "烧烤", "拉面", "米线", "快餐", "麦当劳", "肯德基", "食堂", "买菜", "水果", "零食", "面包", "甜品", "点餐", "干饭"],
                ["餐饮", "饮食", "美食", "三餐", "吃饭", "外卖", "食品", "伙食"],
                ["restaurant", "fastfood", "local_dining"]
            ),
            (
                ["打车", "滴滴", "高德", "地铁", "公交", "高铁", "火车", "机票", "飞机", "加油", "油费", "停车", "高速", "过路费", "单车", "骑行", "出行", "通勤", "车费", "租车", "保养", "洗车"],
                ["交通", "出行", "通勤", "车费", "汽车"],
                ["directions_subway", "directions_car", "flight"]
            ),
            (
                ["超市", "淘宝", "京东", "拼多多", "抖音", "山姆", "盒马", "衣服", "鞋子", "包包", "护肤", "化妆品", "口红", "洗发水", "纸巾", "日用", "买东西", "网购", "快递", "百货", "购物", "零食"],
                ["购物", "日用", "服饰", "美妆", "百货", "消费", "网购"],
                ["shopping_bag", "shopping_cart", "checkroom"]
            ),
            (
                ["房租", "水费", "电费", "水电", "燃气", "物业", "宽带", "网费", "话费", "流量", "充话费", "家具", "家电", "家居", "维修", "保洁"],
                ["居家", "住房", "房租", "生活", "水电", "通讯"],
                ["home", "bolt", "phone_iphone"]
            ),
            (
                ["看病", "医院", "挂号", "买药", "药店", "体检", "牙科", "感冒", "诊所", "医疗", "医保", "保健"],
                ["医疗", "健康", "看病", "医药"],
                ["medical_services", "local_hospital"]
            ),
            (
                ["电影", "看电影", "游戏", "充值", "会员", "vip", "ktv", "密室", "剧本杀", "演出", "演唱会", "旅游", "门票", "酒店", "娱乐", "健身", "羽毛球", "游泳"],
                ["娱乐", "休闲", "运动", "健身", "旅行", "旅游", "会员"],
                ["movie", "sports_esports", "fitness_center", "card_membership"]
            ),
            (
                ["手机", "电脑", "耳机", "键盘", "鼠标", "平板", "ipad", "相机", "充电宝", "数据线", "数码", "电子"],
                ["数码", "电子", "科技", "设备"],
                ["devices", "smartphone", "laptop"]
            ),
            (
                ["买书", "书籍", "课程", "培训", "报名", "考试", "文具", "学费", "学习", "资料", "打印"],
                ["学习", "教育", "书籍", "办公"],
                ["school", "menu_book"]
            ),
            (
                ["红包", "礼金", "份子钱", "送礼", "礼物", "请客", "孝敬", "转账给", "人情", "鲜花"],
                ["人情", "礼物", "社交", "红包"],
                ["card_giftcard", "volunteer_activism"]
            ),
            (
                ["猫粮", "狗粮", "猫砂", "宠物", "铲屎", "猫咪", "狗狗"],
                ["宠物", "猫咪", "狗狗"],
                ["pets"]
            ),
            (
                ["工资", "薪水", "薪资", "发薪", "底薪"],
                ["工资", "薪资", "薪水"],
                ["payments", "account_balance_wallet", "work"]
            ),
            (
                ["奖金", "年终奖", "绩效", "提成", "分红"],
                ["奖金", "绩效", "分红"],
                ["emoji_events", "trending_up"]
            ),
            (
                ["兼职", "副业", "稿费", "外包", "闲鱼", "二手"],
                ["兼职", "副业", "其他"],
                ["work", "storefront"]
            ),
            (
                ["理财", "利息", "基金", "股票", "收益"],
                ["理财", "投资", "收益"],
                ["trending_up", "savings"]
            ),
            (
                ["退款", "返现", "报销到账"],
                ["退款", "报销", "其他"],
                ["replay", "receipt_long"]
            )
        ]

        for group in semanticGroups {
            if group.keywords.contains(where: { lower.contains($0) }) {
                for hint in group.catHints {
                    if let hit = nonOther.first(where: { $0.name.lowercased().contains(hint) }) {
                        return hit
                    }
                }
                for iconHint in group.iconHints {
                    if let hit = nonOther.first(where: { $0.iconKey == iconHint }) {
                        return hit
                    }
                }
            }
        }

        // 4. 兜底：「其他」分类或第一个启用分类
        return pool.first(where: { $0.isOtherCategory }) ?? pool.first
    }

    private static func matchUserAccount(sentence: String, accounts: [Account]) -> Account? {
        guard !accounts.isEmpty else { return nil }
        let lower = sentence.lowercased()
        for acc in accounts {
            let n = acc.name.trimmingCharacters(in: .whitespaces).lowercased()
            if !n.isEmpty && lower.contains(n) {
                return acc
            }
        }
        let aliases: [(kw: String, target: String)] = [
            ("微信", "微信"), ("wechat", "微信"),
            ("支付宝", "支付宝"), ("花呗", "支付宝"),
            ("现金", "现金"), ("银行卡", "银行"), ("信用卡", "信用"), ("储蓄卡", "银行")
        ]
        for (kw, target) in aliases where lower.contains(kw) {
            if let hit = accounts.first(where: { $0.name.contains(target) }) {
                return hit
            }
        }
        return accounts.first
    }

    private static func buildCleanNote(original: String, stripped: String, categoryName: String?) -> String {
        var note = stripped
        let fillers = ["待报销", "报销", "不入账", "不计入统计", "不计收支", "花费", "花了", "消费", "支付", "付款", "支出", "收入", "买了", "用微信", "用支付宝", "微信支付", "支付宝支付"]
        for f in fillers {
            note = note.replacingOccurrences(of: f, with: " ")
        }
        let compact = note
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: "，。,.、：:；; "))
        if !compact.isEmpty {
            return String(compact.prefix(36))
        }
        return String(original.prefix(36))
    }
}

// MARK: - Apple Vision Payment Screenshot Amount OCR (iOS Exclusive)

enum ScreenshotAmountOCR {

    private struct RankedCandidate {
        let value: Double
        let score: Int
    }

    static func recognize(imageData: Data) async -> PendingOCRAmountPayload {
        guard let uiImage = UIImage(data: imageData), let cgImage = uiImage.cgImage else {
            return PendingOCRAmountPayload(candidates: [], suggestedNote: "", rawText: "", createdAtMs: Date.nowMs)
        }
        return await recognize(cgImage: cgImage)
    }

    static func recognize(cgImage: CGImage) async -> PendingOCRAmountPayload {
        await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { req, _ in
                let observations = (req.results as? [VNRecognizedTextObservation]) ?? []
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                let payload = extractCandidates(from: lines)
                continuation.resume(returning: payload)
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(returning: PendingOCRAmountPayload(candidates: [], suggestedNote: "", rawText: "", createdAtMs: Date.nowMs))
                }
            }
        }
    }

    static func extractCandidates(from lines: [String]) -> PendingOCRAmountPayload {
        var ranked: [RankedCandidate] = []
        let highKeywords = ["实付", "支付成功", "付款成功", "实付款", "合计", "总计", "应付", "支付金额", "付款金额", "交易金额", "扣款", "已支付", "账单金额"]
        let ignoreLineKeywords = ["订单号", "交易单号", "商户单号", "流水号", "卡号", "手机", "电话", "积分", "余额", "满减", "优惠券"]

        let numRegex = try? NSRegularExpression(pattern: "([¥￥\\-+]?)\\s*([0-9]{1,6}(?:,[0-9]{3})*(?:\\.[0-9]{1,2})?)")

        for (idx, rawLine) in lines.enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if ignoreLineKeywords.contains(where: { line.contains($0) }) { continue }
            // 跳过纯时间/日期行如 14:25 或 2027-01-02
            if line.range(of: "^\\d{1,2}:\\d{2}(:\\d{2})?$", options: .regularExpression) != nil { continue }

            let hasHighContext = highKeywords.contains(where: { line.contains($0) })
                || (idx > 0 && highKeywords.contains(where: { lines[idx - 1].contains($0) }))

            guard let regex = numRegex else { continue }
            let ns = line as NSString
            let matches = regex.matches(in: line, range: NSRange(location: 0, length: ns.length))
            for m in matches where m.numberOfRanges >= 3 {
                let prefix = ns.substring(with: m.range(at: 1))
                let numRaw = ns.substring(with: m.range(at: 2))
                let cleanNum = numRaw.replacingOccurrences(of: ",", with: "")
                guard let val = Double(cleanNum), val >= 0.01, val <= 500_000 else { continue }

                // 排除年份(2020..2035)或无小数且紧邻年月日的数字
                let isLikelyYear = !cleanNum.contains(".") && val >= 2020 && val <= 2035 && prefix.isEmpty
                if isLikelyYear { continue }

                // 排除紧跟着冒号(时间)或百分号(折扣)的数字
                let endLoc = m.range.location + m.range.length
                if endLoc < ns.length {
                    let nextChar = ns.substring(with: NSRange(location: endLoc, length: 1))
                    if nextChar == ":" || nextChar == "%" || nextChar == "年" || nextChar == "月" || nextChar == "日" {
                        continue
                    }
                }

                var score = 10
                if prefix == "¥" || prefix == "￥" { score += 45 }
                if prefix == "-" || prefix == "+" { score += 28 }
                if cleanNum.contains(".") { score += 30 }
                if hasHighContext { score += 35 }
                if line.count <= 14 { score += 12 } // 独立大字金额行通常是主角

                ranked.append(RankedCandidate(value: (val * 100.0).rounded() / 100.0, score: score))
            }
        }

        // 去重并按最高分排序，最多保留 8 个候选数字
        var bestByVal: [Double: Int] = [:]
        for c in ranked {
            bestByVal[c.value] = max(bestByVal[c.value] ?? 0, c.score)
        }
        let sortedValues = bestByVal
            .sorted { $0.value > $1.value }
            .prefix(8)
            .map { $0.key }

        // 尝试提取商户名或备注线索
        let skipNoteWords = ["支付成功", "付款成功", "微信支付", "支付宝", "完成", "查看账单", "实付款", "交易成功", "支付方式", "收款方", "订单信息", "全部账单", "零钱", "花呗", "余额宝"]
        let merchantHint = lines.first(where: { raw in
            let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard s.count >= 2 && s.count <= 18 else { return false }
            if s.range(of: "^[¥￥\\-+0-9.,:%\\s]+$", options: .regularExpression) != nil { return false }
            if skipNoteWords.contains(where: { s.contains($0) }) { return false }
            if s.contains("202") && (s.contains("-") || s.contains("/") || s.contains("年")) { return false }
            return true
        }) ?? ""

        return PendingOCRAmountPayload(
            candidates: sortedValues,
            suggestedNote: merchantHint,
            rawText: lines.prefix(12).joined(separator: " "),
            createdAtMs: Date.nowMs
        )
    }
}
