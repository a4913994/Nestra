import Foundation

public enum AppDataSafety: String, Codable, Sendable, Equatable {
    case localOnly = "local_only"
    case mixed = "mixed"
    case cloudSafe = "cloud_safe"
}

public struct LocalAppKnowledge: Sendable, Equatable {
    public let bundleID: String
    public let nameZH: String
    public let nameEN: String
    public let categoryZH: String
    public let categoryEN: String
    public let developerZH: String
    public let developerEN: String
    public let dataSafety: AppDataSafety
    public let reinstallSafe: Bool
    public let bloatReasonZH: String
    public let bloatReasonEN: String
    public let playbookTitleZH: String
    public let playbookTitleEN: String
    public let playbookStepsZH: String
    public let playbookStepsEN: String

    public init(
        bundleID: String,
        nameZH: String,
        nameEN: String,
        categoryZH: String,
        categoryEN: String,
        developerZH: String,
        developerEN: String,
        dataSafety: AppDataSafety,
        reinstallSafe: Bool,
        bloatReasonZH: String,
        bloatReasonEN: String,
        playbookTitleZH: String,
        playbookTitleEN: String,
        playbookStepsZH: String,
        playbookStepsEN: String
    ) {
        self.bundleID = bundleID
        self.nameZH = nameZH
        self.nameEN = nameEN
        self.categoryZH = categoryZH
        self.categoryEN = categoryEN
        self.developerZH = developerZH
        self.developerEN = developerEN
        self.dataSafety = dataSafety
        self.reinstallSafe = reinstallSafe
        self.bloatReasonZH = bloatReasonZH
        self.bloatReasonEN = bloatReasonEN
        self.playbookTitleZH = playbookTitleZH
        self.playbookTitleEN = playbookTitleEN
        self.playbookStepsZH = playbookStepsZH
        self.playbookStepsEN = playbookStepsEN
    }
}

/// 100% Local, Offline-First Encyclopedia covering 75+ popular Chinese & Global iOS apps.
/// Zero external server required; bilingual Chinese (`zh-Hans`) & English (`en`) cleanup playbooks,
/// safety ratings, publishers, and bloat diagnostics.
public enum LocalAppKnowledgeBase {
    public static let entries: [LocalAppKnowledge] = [
        // MARK: - 社交与通讯 (Social & Messaging)
        .init(
            bundleID: "com.tencent.xin", nameZH: "微信", nameEN: "WeChat",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "腾讯科技", developerEN: "Tencent",
            dataSafety: .localOnly, reinstallSafe: false,
            bloatReasonZH: "群聊视频、历史原图与小程序缓存长期堆积",
            bloatReasonEN: "Group chat videos, original photos & Mini Program caches",
            playbookTitleZH: "微信安全瘦身指引（严禁直接卸载，先清缓存）",
            playbookTitleEN: "WeChat Safe Slimming Guide (Do NOT uninstall first)",
            playbookStepsZH: "1. 在 iPhone 打开微信 →「我」→「设置」→「通用」→「存储空间」；\n2. 点击「清理缓存」（通常立刻腾出 1–4 GB，不影响任何聊天记录）；\n3. 点击「管理聊天记录」，按体积排序清理群聊大视频与历史原图；\n4. 如需换机或彻底重装，务必先通过微信 Mac 端完成聊天记录备份。",
            playbookStepsEN: "1. Open WeChat → Me → Settings → General → Storage;\n2. Tap 'Clear Cache' (typically frees 1–4 GB without losing any chats);\n3. Tap 'Manage Chat History' and remove large group videos & old originals;\n4. Always back up chats to WeChat for Mac before uninstalling."
        ),
        .init(
            bundleID: "com.tencent.ww", nameZH: "企业微信", nameEN: "WeCom",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "腾讯科技", developerEN: "Tencent",
            dataSafety: .mixed, reinstallSafe: false,
            bloatReasonZH: "工作群文档、历史原图与微盘本地缓存",
            bloatReasonEN: "Work group files, images & local WeDrive cache",
            playbookTitleZH: "企业微信瘦身指引", playbookTitleEN: "WeCom Cleanup Guide",
            playbookStepsZH: "打开企业微信 →「我」→「设置」→「通用」→「存储空间」→ 先清缓存，再按体积清理旧项目群大文件（公司云端记录不受影响）。",
            playbookStepsEN: "Open WeCom → Me → Settings → General → Storage → Clear cache and old workgroup attachments."
        ),
        .init(
            bundleID: "com.tencent.mqq", nameZH: "QQ", nameEN: "QQ",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "腾讯科技", developerEN: "Tencent",
            dataSafety: .mixed, reinstallSafe: false,
            bloatReasonZH: "QQ 群图片、表情包缓存与聊天文件",
            bloatReasonEN: "Group photos, sticker packs & chat file caches",
            playbookTitleZH: "QQ 安全瘦身指引", playbookTitleEN: "QQ Cleanup Guide",
            playbookStepsZH: "打开 QQ → 左上角头像 →「设置」→「通用」→「存储空间」→ 清理缓存与旧群聊视频。",
            playbookStepsEN: "Open QQ → Avatar → Settings → General → Storage → Clear cache and large group videos."
        ),
        .init(
            bundleID: "com.tencent.tim", nameZH: "TIM", nameEN: "TIM",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "腾讯科技", developerEN: "Tencent",
            dataSafety: .mixed, reinstallSafe: false,
            bloatReasonZH: "办公群文件与历史消息缓存",
            bloatReasonEN: "Office group files & message caches",
            playbookTitleZH: "TIM 瘦身指引", playbookTitleEN: "TIM Cleanup Guide",
            playbookStepsZH: "打开 TIM →「设置」→「通用」→「存储空间」→ 清理缓存文件，可保留近期云端漫游记录。",
            playbookStepsEN: "Open TIM → Settings → General → Storage → Clear cached files."
        ),
        .init(
            bundleID: "com.laiwang.DingTalk", nameZH: "钉钉", nameEN: "DingTalk",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "阿里巴巴", developerEN: "Alibaba",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "钉盘预览缓存、会议录屏与工作群媒体",
            bloatReasonEN: "DingDrive previews, meeting media & chat caches",
            playbookTitleZH: "钉钉瘦身指引（云端同步安全）", playbookTitleEN: "DingTalk Cleanup Guide",
            playbookStepsZH: "打开钉钉 →「我的」→「设置」→「通用」→「存储空间」→ 清理缓存；消息与钉盘文件均在云端，必要时卸载重装安全。",
            playbookStepsEN: "Open DingTalk → Mine → Settings → General → Storage → Clear cache (cloud synced; safe to reinstall)."
        ),
        .init(
            bundleID: "com.bytedance.ee.lark", nameZH: "飞书", nameEN: "Feishu / Lark",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "字节跳动", developerEN: "ByteDance",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "云文档离线渲染缓存、群视频与妙记音频缓存",
            bloatReasonEN: "Docs offline cache, group videos & Minutes media",
            playbookTitleZH: "飞书极速瘦身指引", playbookTitleEN: "Feishu / Lark Cleanup Guide",
            playbookStepsZH: "打开飞书 → 左上角头像 →「设置」→「存储空间」→ 清理缓存；全部聊天与云文档均实时云同步，重装零丢数据。",
            playbookStepsEN: "Open Feishu → Avatar → Settings → Storage → Clear cache (100% cloud synced)."
        ),
        .init(
            bundleID: "com.xingin.discover", nameZH: "小红书", nameEN: "Xiaohongshu (RED)",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "行吟信息科技", developerEN: "Xingin",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "高清笔记图片流、短视频预加载缓存（草稿除外）",
            bloatReasonEN: "High-res feed images & short video preload caches",
            playbookTitleZH: "小红书极速瘦身指引", playbookTitleEN: "Xiaohongshu Cleanup Guide",
            playbookStepsZH: "打开小红书 →「我」→「设置」→「通用设置」→「存储空间」→ 清理缓存（注意：未发布的本地草稿箱不会同步云端，卸载前请确认草稿已发布）。",
            playbookStepsEN: "Open Xiaohongshu → Me → Settings → General → Storage → Clear cache (verify unpublished drafts first)."
        ),
        .init(
            bundleID: "com.zhihu.ios", nameZH: "知乎", nameEN: "Zhihu",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "智者天下", developerEN: "Zhihu",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "长图回答、盐选书刊与视频流缓存",
            bloatReasonEN: "Answer images, audio books & video feed caches",
            playbookTitleZH: "知乎瘦身指引", playbookTitleEN: "Zhihu Cleanup Guide",
            playbookStepsZH: "打开知乎 →「我的」→ 右上角「设置」→「清除缓存」；账号收藏与盐选权益全在云端，卸载重装完全安全。",
            playbookStepsEN: "Open Zhihu → Mine → Settings → Clear Cache (fully cloud synced)."
        ),
        .init(
            bundleID: "com.sina.weibo", nameZH: "微博", nameEN: "Weibo",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "新浪微博", developerEN: "Weibo Corp",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "海量高清原图、动图与信息流视频缓存",
            bloatReasonEN: "High-res photos, GIFs & feed video caches",
            playbookTitleZH: "微博极速瘦身指引", playbookTitleEN: "Weibo Cleanup Guide",
            playbookStepsZH: "打开微博 →「我」→「设置」→「清理缓存」→ 一键清空图片与视频缓存；或直接卸载重装立即清零。",
            playbookStepsEN: "Open Weibo → Me → Settings → Clear Cache, or reinstall safely."
        ),
        .init(
            bundleID: "com.douban.frodo", nameZH: "豆瓣", nameEN: "Douban",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "豆瓣", developerEN: "Douban",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "小组图集与影视剧照缓存",
            bloatReasonEN: "Group images & movie poster caches",
            playbookTitleZH: "豆瓣瘦身指引", playbookTitleEN: "Douban Cleanup Guide",
            playbookStepsZH: "打开豆瓣 →「我的」→「设置」→「清理缓存」，所有书影音标记均在云端保存。",
            playbookStepsEN: "Open Douban → Me → Settings → Clear Cache (cloud synced)."
        ),
        .init(
            bundleID: "com.baidu.tieba", nameZH: "百度贴吧", nameEN: "Baidu Tieba",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "百度", developerEN: "Baidu",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "长帖图楼与信息流视频缓存",
            bloatReasonEN: "Thread image walls & video preload caches",
            playbookTitleZH: "百度贴吧瘦身指引", playbookTitleEN: "Baidu Tieba Cleanup Guide",
            playbookStepsZH: "打开贴吧 →「我的」→「设置」→「清除缓存」，或直接卸载重装。",
            playbookStepsEN: "Open Tieba → Mine → Settings → Clear Cache, or reinstall safely."
        ),
        .init(
            bundleID: "ph.telegra.Telegraph", nameZH: "Telegram", nameEN: "Telegram",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Telegram FZ-LLC", developerEN: "Telegram",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "频道大视频、原图与媒体文件自动缓存（极易膨胀到 10+ GB）",
            bloatReasonEN: "Channel videos & media auto-cache (frequently grows to 10+ GB)",
            playbookTitleZH: "Telegram 秒腾数 GB 指南（最有效！）", playbookTitleEN: "Telegram Instant Multi-GB Slimming",
            playbookStepsZH: "打开 Telegram →「Settings」→「Data and Storage」→「Storage Usage」→ 点击「Clear Entire Cache」；建议顺手把 Maximum Cache Size 设为 5 GB（所有普通聊天均在云端，清空零丢失）。",
            playbookStepsEN: "Open Telegram → Settings → Data and Storage → Storage Usage → Tap 'Clear Entire Cache' and cap Maximum Cache Size to 5 GB."
        ),
        .init(
            bundleID: "net.whatsapp.WhatsApp", nameZH: "WhatsApp", nameEN: "WhatsApp",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Meta", developerEN: "Meta",
            dataSafety: .localOnly, reinstallSafe: false,
            bloatReasonZH: "本地加密聊天媒体与重复转发视频",
            bloatReasonEN: "Local chat media & forwarded videos",
            playbookTitleZH: "WhatsApp 安全瘦身指引（注意先备份 iCloud）", playbookTitleEN: "WhatsApp Safe Storage Cleanup",
            playbookStepsZH: "打开 WhatsApp →「Settings」→「Storage and Data」→「Manage Storage」→ 清理大体积转发视频；卸载前请先确认 iCloud Chat Backup 已完成。",
            playbookStepsEN: "Open WhatsApp → Settings → Storage and Data → Manage Storage → Delete large forwarded videos. Verify iCloud backup before uninstalling."
        ),
        .init(
            bundleID: "com.hammerandchisel.discord", nameZH: "Discord", nameEN: "Discord",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Discord Inc.", developerEN: "Discord",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "服务器图片、GIF 与视频媒体缓存",
            bloatReasonEN: "Server media, GIFs & video caches",
            playbookTitleZH: "Discord 瘦身指引", playbookTitleEN: "Discord Cleanup Guide",
            playbookStepsZH: "打开 Discord → 右下角「You」→「Settings」→ 底部「Clear Caches」；所有频道消息均在云端，卸载重装安全。",
            playbookStepsEN: "Open Discord → You → Settings → Clear Caches (100% cloud synced)."
        ),
        .init(
            bundleID: "com.atebits.Tweetie2", nameZH: "X (Twitter)", nameEN: "X (Twitter)",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "X Corp.", developerEN: "X Corp.",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "时间线自动播放视频与高清媒体缓存",
            bloatReasonEN: "Auto-play timeline videos & media cache",
            playbookTitleZH: "X 极速瘦身指引", playbookTitleEN: "X (Twitter) Cleanup Guide",
            playbookStepsZH: "打开 X → 头像 →「Settings and privacy」→「Accessibility, display, and languages」→「Data usage」→「Media storage」→ 清除媒体缓存。",
            playbookStepsEN: "Open X → Avatar → Settings → Accessibility, display & languages → Data usage → Media storage → Clear media storage."
        ),
        .init(
            bundleID: "com.burbn.instagram", nameZH: "Instagram", nameEN: "Instagram",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Meta", developerEN: "Meta",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "Reels 短视频与 Stories 高清图预加载",
            bloatReasonEN: "Reels video & Stories image preload caches",
            playbookTitleZH: "Instagram 瘦身指引", playbookTitleEN: "Instagram Cleanup Guide",
            playbookStepsZH: "Instagram iOS 版没有内置清缓存按钮；因帖子、私信全在云端，体积超过 2 GB 时直接卸载重装最彻底。",
            playbookStepsEN: "Instagram for iOS has no in-app cache clearer; since all posts & DMs live in the cloud, reinstalling cleanly frees 100% of cache."
        ),
        .init(
            bundleID: "com.burbn.barcelona", nameZH: "Threads", nameEN: "Threads",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Meta", developerEN: "Meta",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "信息流媒体缓存", bloatReasonEN: "Feed media cache",
            playbookTitleZH: "Threads 瘦身指引", playbookTitleEN: "Threads Cleanup Guide",
            playbookStepsZH: "数据全在云端，缓存偏大时直接卸载重装即可瞬间清零。",
            playbookStepsEN: "Fully cloud synced — reinstall anytime to reclaim bloated cache."
        ),
        .init(
            bundleID: "jp.naver.line", nameZH: "LINE", nameEN: "LINE",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "LY Corporation", developerEN: "LY Corporation",
            dataSafety: .localOnly, reinstallSafe: false,
            bloatReasonZH: "聊天照片、语音与贴图缓存", bloatReasonEN: "Chat photos, voice clips & stickers",
            playbookTitleZH: "LINE 安全瘦身指引（注意保留聊天记录）", playbookTitleEN: "LINE Safe Cleanup Guide",
            playbookStepsZH: "打开 LINE →「Settings」→「Chats」→「Delete data」→ 仅勾选「Cache」清理，切勿误删聊天记录。",
            playbookStepsEN: "Open LINE → Settings → Chats → Delete data → Clear 'Cache' only."
        ),
        .init(
            bundleID: "com.tinyspeck.chatlyio", nameZH: "Slack", nameEN: "Slack",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Salesforce", developerEN: "Salesforce",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "工作区文件预览与图片缓存", bloatReasonEN: "Workspace file & image caches",
            playbookTitleZH: "Slack 瘦身指引", playbookTitleEN: "Slack Cleanup Guide",
            playbookStepsZH: "打开 Slack →「You」→「Preferences」→「Advanced」→「Reset Cache」。",
            playbookStepsEN: "Open Slack → You → Preferences → Advanced → Reset Cache."
        ),

        // MARK: - 影音与直播 (Video, Music & Streaming)
        .init(
            bundleID: "com.ss.iphone.ugc.Aweme", nameZH: "抖音", nameEN: "Douyin",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "字节跳动", developerEN: "ByteDance",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "刷过的短视频预加载、特效贴纸包与直播资源缓存",
            bloatReasonEN: "Preloaded short videos, effect packs & live assets",
            playbookTitleZH: "抖音极速瘦身指引", playbookTitleEN: "Douyin Cleanup Guide",
            playbookStepsZH: "打开抖音 →「我」→ 右上角「≡」→「设置」→「清理占用空间」→ 一键清理临时文件与视频缓存（注意确认无未发布本地草稿；账号喜欢与收藏均在云端）。",
            playbookStepsEN: "Open Douyin → Me → Menu (≡) → Settings → Free Up Space → Clear temporary files & video cache."
        ),
        .init(
            bundleID: "com.ss.iphone.ugc.AwemeLite", nameZH: "抖音极速版", nameEN: "Douyin Lite",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "字节跳动", developerEN: "ByteDance",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "短视频缓存与活动素材包", bloatReasonEN: "Short video & campaign caches",
            playbookTitleZH: "抖音极速版瘦身指引", playbookTitleEN: "Douyin Lite Cleanup Guide",
            playbookStepsZH: "打开抖音极速版 →「我」→「设置」→「清理占用空间」→ 清空缓存，或直接卸载重装。",
            playbookStepsEN: "Open Douyin Lite → Me → Settings → Free Up Space, or reinstall safely."
        ),
        .init(
            bundleID: "com.ss.iphone.ugc.AwemeSelection", nameZH: "抖音精选", nameEN: "Douyin Selection",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "字节跳动", developerEN: "ByteDance",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "中长高清视频流预加载缓存", bloatReasonEN: "HD mid-form video preload cache",
            playbookTitleZH: "抖音精选瘦身指引", playbookTitleEN: "Douyin Selection Cleanup Guide",
            playbookStepsZH: "打开抖音精选 →「我」→「设置」→「清理缓存」，或直接卸载重装，收藏历史全在云端。",
            playbookStepsEN: "Open Douyin Selection → Me → Settings → Clear Cache, or reinstall safely."
        ),
        .init(
            bundleID: "com.jiangjia.gif", nameZH: "快手", nameEN: "Kuaishou",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "快手科技", developerEN: "Kuaishou",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "短视频预缓存与直播礼物动效包", bloatReasonEN: "Short video & live gift effect caches",
            playbookTitleZH: "快手瘦身指引", playbookTitleEN: "Kuaishou Cleanup Guide",
            playbookStepsZH: "打开快手 →「≡」→「设置」→「清理缓存」→ 清除应用缓存（确认草稿箱无未发布视频）。",
            playbookStepsEN: "Open Kuaishou → Menu → Settings → Clear Cache."
        ),
        .init(
            bundleID: "tv.danmaku.bilianime", nameZH: "哔哩哔哩", nameEN: "Bilibili",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "上海幻电 (B站)", developerEN: "Bilibili",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线缓存番剧/4K 视频、直播录屏与弹幕图片缓存",
            bloatReasonEN: "Offline downloaded 4K videos, anime & feed caches",
            playbookTitleZH: "B 站瘦身指引（先查离线缓存）", playbookTitleEN: "Bilibili Cleanup Guide",
            playbookStepsZH: "1. 打开 B 站 →「我的」→「离线缓存」删除已看完的高清视频；\n2. 进入「设置」→「清理存储空间」清空临时图片与播放缓存。",
            playbookStepsEN: "1. Open Bilibili → Mine → Offline Downloads → remove watched videos;\n2. Go to Settings → Clean Storage to clear temp caches."
        ),
        .init(
            bundleID: "com.google.ios.youtube", nameZH: "YouTube", nameEN: "YouTube",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "Google", developerEN: "Google",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "Premium 离线下载视频与缩略图缓存",
            bloatReasonEN: "Offline Premium downloads & thumbnail cache",
            playbookTitleZH: "YouTube 瘦身指引", playbookTitleEN: "YouTube Cleanup Guide",
            playbookStepsZH: "打开 YouTube →「You」→「Downloads」删除已看完的离线视频；若「文稿与数据」仍偏大，直接卸载重装最快捷。",
            playbookStepsEN: "Open YouTube → You → Downloads to remove offline videos, or reinstall safely to flush cache."
        ),
        .init(
            bundleID: "com.netflix.Netflix", nameZH: "Netflix", nameEN: "Netflix",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "Netflix, Inc.", developerEN: "Netflix",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "智能下载（Smart Downloads）离线剧集",
            bloatReasonEN: "Smart Downloads offline episodes",
            playbookTitleZH: "Netflix 瘦身指引", playbookTitleEN: "Netflix Cleanup Guide",
            playbookStepsZH: "打开 Netflix →「My Netflix」→「Downloads」清理已看剧集，并在 App Settings 中关闭「Downloads for You」。",
            playbookStepsEN: "Open Netflix → My Netflix → Downloads to clear watched episodes; toggle off 'Downloads for You'."
        ),
        .init(
            bundleID: "com.qiyi.iphone", nameZH: "爱奇艺", nameEN: "iQIYI",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "爱奇艺", developerEN: "iQIYI",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线剧集与 4K 预加载缓存", bloatReasonEN: "Offline dramas & 4K buffer cache",
            playbookTitleZH: "爱奇艺瘦身指引", playbookTitleEN: "iQIYI Cleanup Guide",
            playbookStepsZH: "打开爱奇艺 →「我的」→「下载」清理已看剧集 →「设置」→「清理缓存」。",
            playbookStepsEN: "Open iQIYI → Mine → Downloads → Clear watched episodes, then Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.tencent.live4iphone", nameZH: "腾讯视频", nameEN: "Tencent Video",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "腾讯科技", developerEN: "Tencent",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线缓存剧集与播放器缓存", bloatReasonEN: "Offline episodes & player caches",
            playbookTitleZH: "腾讯视频瘦身指引", playbookTitleEN: "Tencent Video Cleanup Guide",
            playbookStepsZH: "打开腾讯视频 →「个人中心」→「离线缓存」删除旧剧集 →「设置」→「清理缓存」。",
            playbookStepsEN: "Open Tencent Video → Profile → Offline Downloads, then Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.youku.YouKu", nameZH: "优酷视频", nameEN: "Youku",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "阿里巴巴", developerEN: "Alibaba",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线视频与封面图缓存", bloatReasonEN: "Offline videos & thumbnail caches",
            playbookTitleZH: "优酷瘦身指引", playbookTitleEN: "Youku Cleanup Guide",
            playbookStepsZH: "打开优酷 →「我的」→「缓存」删除已看剧集，并在「设置」中清理缓存。",
            playbookStepsEN: "Open Youku → Mine → Downloads & Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.hunantv.imgotv", nameZH: "芒果TV", nameEN: "Mango TV",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "芒果超媒", developerEN: "Mango TV",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "综艺离线缓存与贴片缓存", bloatReasonEN: "Offline variety shows & preload caches",
            playbookTitleZH: "芒果TV 瘦身指引", playbookTitleEN: "Mango TV Cleanup Guide",
            playbookStepsZH: "打开芒果TV →「我的」→「离线缓存」删除旧节目 →「设置」→「清理缓存」。",
            playbookStepsEN: "Open Mango TV → Mine → Offline Downloads, then Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.tencent.QQMusic", nameZH: "QQ音乐", nameEN: "QQ Music",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "腾讯音乐", developerEN: "Tencent Music",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "无损 FLAC / 臻品母带边听边存音乐缓存（单首 30–80 MB）",
            bloatReasonEN: "Lossless FLAC/Master audio stream cache (30–80 MB/track)",
            playbookTitleZH: "QQ 音乐瘦身指引", playbookTitleEN: "QQ Music Cleanup Guide",
            playbookStepsZH: "打开 QQ 音乐 →「我的」→ 右上角「≡」→「设置」→「清理占用空间」→ 清理「歌曲缓存」（歌单与收藏全在云端）。",
            playbookStepsEN: "Open QQ Music → Mine → Settings → Clean Storage → Clear Song Cache (playlists are cloud synced)."
        ),
        .init(
            bundleID: "com.netease.cloudmusic", nameZH: "网易云音乐", nameEN: "NetEase Cloud Music",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "网易", developerEN: "NetEase",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "超清母带/无损边听边存缓存与动态皮肤包",
            bloatReasonEN: "Hi-Res/lossless streaming cache & dynamic skins",
            playbookTitleZH: "网易云音乐瘦身指引", playbookTitleEN: "NetEase Music Cleanup Guide",
            playbookStepsZH: "打开网易云音乐 → 左上角「≡」→「设置」→「清理缓存」→ 一键清理音乐缓存，建议将最大缓存上限设为 1–2 GB。",
            playbookStepsEN: "Open NetEase Music → Menu → Settings → Clear Cache and cap cache size to 1–2 GB."
        ),
        .init(
            bundleID: "com.spotify.client", nameZH: "Spotify", nameEN: "Spotify",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "Spotify AB", developerEN: "Spotify",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "已下载歌单与高码率播客/音频流缓存",
            bloatReasonEN: "Downloaded playlists & high-bitrate audio cache",
            playbookTitleZH: "Spotify 瘦身指引", playbookTitleEN: "Spotify Cleanup Guide",
            playbookStepsZH: "打开 Spotify → 头像 →「Settings and privacy」→「Data-saving and offline」→「Storage」→ 点击「Clear cache」。",
            playbookStepsEN: "Open Spotify → Avatar → Settings → Data-saving & offline → Storage → Clear cache."
        ),
        .init(
            bundleID: "com.luna.music", nameZH: "汽水音乐", nameEN: "Soda Music",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "字节跳动", developerEN: "ByteDance",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "高音质歌曲预加载缓存", bloatReasonEN: "High-quality audio preload cache",
            playbookTitleZH: "汽水音乐瘦身指引", playbookTitleEN: "Soda Music Cleanup Guide",
            playbookStepsZH: "打开汽水音乐 →「我的」→「设置」→「清理缓存」，所有歌单同步抖音/汽水云端。",
            playbookStepsEN: "Open Soda Music → Me → Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.yy.kiwi", nameZH: "虎牙直播", nameEN: "Huya Live",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "虎牙", developerEN: "Huya",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "直播礼物全屏特效包与回放缓存",
            bloatReasonEN: "Live gift animation packs & replay caches",
            playbookTitleZH: "虎牙直播瘦身指引", playbookTitleEN: "Huya Live Cleanup Guide",
            playbookStepsZH: "打开虎牙 →「我的」→「设置」→「清理缓存」清空礼物动效资源包，或直接卸载重装。",
            playbookStepsEN: "Open Huya → Mine → Settings → Clear Cache, or reinstall safely."
        ),
        .init(
            bundleID: "com.douyu.live", nameZH: "斗鱼直播", nameEN: "DouYu",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "斗鱼", developerEN: "DouYu",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "礼物动效资源与直播切片缓存", bloatReasonEN: "Gift assets & stream clip caches",
            playbookTitleZH: "斗鱼瘦身指引", playbookTitleEN: "DouYu Cleanup Guide",
            playbookStepsZH: "打开斗鱼 →「我的」→「设置」→「清理缓存」，所有关注与鱼翅余额均在云端。",
            playbookStepsEN: "Open DouYu → Mine → Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.gemd.iting", nameZH: "喜马拉雅", nameEN: "Ximalaya",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "喜马拉雅", developerEN: "Ximalaya",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "有声书离线下载与播放历史音频缓存",
            bloatReasonEN: "Offline audiobooks & playback caches",
            playbookTitleZH: "喜马拉雅瘦身指引", playbookTitleEN: "Ximalaya Cleanup Guide",
            playbookStepsZH: "打开喜马拉雅 →「我的」→「已下载」清理已听完的专辑 →「设置」→「清理占用空间」。",
            playbookStepsEN: "Open Ximalaya → Mine → Downloads to remove finished books, then Settings → Clean Storage."
        ),
        .init(
            bundleID: "app.podcast.cosmos", nameZH: "小宇宙", nameEN: "Xiaoyuzhou Podcast",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "即刻 / 小宇宙", developerEN: "Jike",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "长播客单集离线音频缓存（单期 60–150 MB）",
            bloatReasonEN: "Long-form podcast audio caches (60–150 MB/episode)",
            playbookTitleZH: "小宇宙瘦身指引", playbookTitleEN: "Xiaoyuzhou Cleanup Guide",
            playbookStepsZH: "打开小宇宙 →「个人」→「设置」→「存储空间管理」→ 清理已听完的播客缓存。",
            playbookStepsEN: "Open Xiaoyuzhou → Profile → Settings → Storage → Clear played episode caches."
        ),

        // MARK: - 购物与金融 (Shopping & Finance)
        .init(
            bundleID: "com.alipay.iphoneclient", nameZH: "支付宝", nameEN: "Alipay",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "蚂蚁集团", developerEN: "Ant Group",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "海量小程序包、蚂蚁森林/庄园 H5 素材与生活号视频缓存",
            bloatReasonEN: "Mini Program packages, H5 assets & feed video caches",
            playbookTitleZH: "支付宝安全瘦身指引", playbookTitleEN: "Alipay Cleanup Guide",
            playbookStepsZH: "打开支付宝 →「我的」→ 右上角「设置」→「通用」→「存储空间管理」→ 清理缓存与小程序资源（所有账单、余额与卡包均在云端，绝不影响资金安全）。",
            playbookStepsEN: "Open Alipay → Me → Settings → General → Storage → Clear cache & Mini Program data (all balances & bills live in the cloud)."
        ),
        .init(
            bundleID: "com.taobao.taobao4iphone", nameZH: "淘宝", nameEN: "Taobao",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "阿里巴巴", developerEN: "Alibaba",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "商品详情长图、直播切片与大促动效资源包",
            bloatReasonEN: "Product detail images, live clips & promo bundles",
            playbookTitleZH: "淘宝极速瘦身指引", playbookTitleEN: "Taobao Cleanup Guide",
            playbookStepsZH: "打开淘宝 →「我的淘宝」→「设置」→「通用」→「清除缓存」；体积超过 2 GB 时直接卸载重装最彻底（订单/购物车全在云端）。",
            playbookStepsEN: "Open Taobao → My Taobao → Settings → General → Clear Cache, or reinstall safely."
        ),
        .init(
            bundleID: "com.360buy.jdmobile", nameZH: "京东", nameEN: "JD.com",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "京东集团", developerEN: "JD.com",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "商品高清图、直播预加载与小程序包缓存",
            bloatReasonEN: "Product imagery, live streams & mini-app caches",
            playbookTitleZH: "京东瘦身指引", playbookTitleEN: "JD.com Cleanup Guide",
            playbookStepsZH: "打开京东 →「我的」→「设置」→「通用」→「清除本地缓存」，或直接卸载重装。",
            playbookStepsEN: "Open JD → Mine → Settings → General → Clear Local Cache, or reinstall safely."
        ),
        .init(
            bundleID: "com.xunmeng.pinduoduo", nameZH: "拼多多", nameEN: "Pinduoduo",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "拼多多", developerEN: "PDD Holdings",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "多多视频预缓存、商品图与互动小游戏资源",
            bloatReasonEN: "Duoduo Video preloads, imagery & mini-game bundles",
            playbookTitleZH: "拼多多瘦身指引", playbookTitleEN: "Pinduoduo Cleanup Guide",
            playbookStepsZH: "打开拼多多 →「个人中心」→「设置」→「清除缓存」；若文稿仍超过 2 GB，直接卸载重装立即清零。",
            playbookStepsEN: "Open Pinduoduo → Profile → Settings → Clear Cache, or reinstall safely."
        ),
        .init(
            bundleID: "com.meituan.imeituan", nameZH: "美团", nameEN: "Meituan",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "美团", developerEN: "Meituan",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "商家门店图、外卖小程序与本地 Web 资源缓存",
            bloatReasonEN: "Merchant photos, mini-programs & web caches",
            playbookTitleZH: "美团瘦身指引", playbookTitleEN: "Meituan Cleanup Guide",
            playbookStepsZH: "打开美团 →「我的」→「设置」→「通用」→「清理缓存」，订单与券包全在云端。",
            playbookStepsEN: "Open Meituan → Mine → Settings → General → Clear Cache."
        ),
        .init(
            bundleID: "me.ele.ios.eleme", nameZH: "饿了么", nameEN: "Ele.me",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "阿里巴巴", developerEN: "Alibaba",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "外卖菜品图与活动页缓存", bloatReasonEN: "Menu photos & promo page caches",
            playbookTitleZH: "饿了么瘦身指引", playbookTitleEN: "Ele.me Cleanup Guide",
            playbookStepsZH: "打开饿了么 →「我的」→「设置」→「通用」→「清理缓存」。",
            playbookStepsEN: "Open Ele.me → Mine → Settings → General → Clear Cache."
        ),
        .init(
            bundleID: "com.dianping.dpscope", nameZH: "大众点评", nameEN: "Dianping",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "美团", developerEN: "Meituan",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "探店图集与短视频评价缓存", bloatReasonEN: "Review photos & short clip caches",
            playbookTitleZH: "大众点评瘦身指引", playbookTitleEN: "Dianping Cleanup Guide",
            playbookStepsZH: "打开大众点评 →「我的」→「设置」→「通用」→「清理缓存」。",
            playbookStepsEN: "Open Dianping → Mine → Settings → General → Clear Cache."
        ),
        .init(
            bundleID: "com.taobao.fleamarket", nameZH: "闲鱼", nameEN: "Idle Fish (Xianyu)",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "阿里巴巴", developerEN: "Alibaba",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "二手宝贝高清实拍图与鱼塘视频缓存",
            bloatReasonEN: "Listing photos & video caches",
            playbookTitleZH: "闲鱼瘦身指引", playbookTitleEN: "Idle Fish Cleanup Guide",
            playbookStepsZH: "打开闲鱼 →「我的」→「设置」→「清除缓存」，所有宝贝与交易记录全在云端。",
            playbookStepsEN: "Open Xianyu → Mine → Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.siwuai.duapp", nameZH: "得物", nameEN: "Poizon (Dewu)",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "识装信息", developerEN: "Poizon",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "球鞋 3D 渲染图与社区视频缓存", bloatReasonEN: "3D product models & community video caches",
            playbookTitleZH: "得物瘦身指引", playbookTitleEN: "Poizon Cleanup Guide",
            playbookStepsZH: "打开得物 →「我」→「设置」→「清理缓存」。",
            playbookStepsEN: "Open Poizon → Me → Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.wudaokou.hippo", nameZH: "盒马", nameEN: "Freshippo (Hema)",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "阿里巴巴", developerEN: "Alibaba",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "生鲜商品高清图缓存", bloatReasonEN: "Product imagery caches",
            playbookTitleZH: "盒马瘦身指引", playbookTitleEN: "Freshippo Cleanup Guide",
            playbookStepsZH: "打开盒马 →「我的」→「设置」→「清理缓存」。",
            playbookStepsEN: "Open Freshippo → Mine → Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.cmbchina.MPB", nameZH: "招商银行", nameEN: "CMB Mobile",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "招商银行", developerEN: "China Merchants Bank",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "金融服务 H5 模块与活动素材缓存",
            bloatReasonEN: "Banking H5 modules & campaign caches",
            playbookTitleZH: "招商银行瘦身指引", playbookTitleEN: "CMB Cleanup Guide",
            playbookStepsZH: "打开招商银行 →「我的」→「设置」→「通用」→「清理缓存」（所有资产均在银行云端，不影响一网通登录）。",
            playbookStepsEN: "Open CMB → Mine → Settings → General → Clear Cache."
        ),
        .init(
            bundleID: "com.pingan.creditcard", nameZH: "平安口袋银行", nameEN: "Ping An Pocket Bank",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "平安银行", developerEN: "Ping An Bank",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "内置理财/信用卡活动页面与小程序缓存",
            bloatReasonEN: "Embedded banking H5 & promo caches",
            playbookTitleZH: "平安口袋银行瘦身指引", playbookTitleEN: "Ping An Bank Cleanup Guide",
            playbookStepsZH: "打开平安口袋银行 →「我的」→「设置」→「清理缓存」即可释放历史 H5 资源。",
            playbookStepsEN: "Open Ping An Bank → Mine → Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.unionpay.chsp", nameZH: "云闪付", nameEN: "UnionPay",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "中国银联", developerEN: "China UnionPay",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "消费券活动页与小程序缓存", bloatReasonEN: "Coupon H5 & mini-app caches",
            playbookTitleZH: "云闪付瘦身指引", playbookTitleEN: "UnionPay Cleanup Guide",
            playbookStepsZH: "打开云闪付 →「我的」→「设置」→「清理缓存」。",
            playbookStepsEN: "Open UnionPay → Mine → Settings → Clear Cache."
        ),

        // MARK: - 出行与生活 (Navigation, Travel & Smart Home)
        .init(
            bundleID: "com.autonavi.amap", nameZH: "高德地图", nameEN: "Amap (Gaode)",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "高德软件", developerEN: "AutoNavi",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线城市地图包、3D 车道级导航模型与语音包",
            bloatReasonEN: "Offline city maps, 3D lane assets & voice packs",
            playbookTitleZH: "高德地图瘦身指引（清旧城市离线地图）", playbookTitleEN: "Amap Cleanup Guide",
            playbookStepsZH: "打开高德地图 →「我的」→「离线地图」删除不再常去的城市地图包；再进入「设置」→「清理缓存」。",
            playbookStepsEN: "Open Amap → Mine → Offline Maps to remove unused cities, then Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.baidu.map", nameZH: "百度地图", nameEN: "Baidu Maps",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "百度", developerEN: "Baidu",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线地图与实景导航素材", bloatReasonEN: "Offline maps & AR navigation caches",
            playbookTitleZH: "百度地图瘦身指引", playbookTitleEN: "Baidu Maps Cleanup Guide",
            playbookStepsZH: "打开百度地图 →「我的」→「离线地图」清理冗余城市包 →「设置」→「清除缓存」。",
            playbookStepsEN: "Open Baidu Maps → Mine → Offline Maps, then Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.xiaojukeji.didi", nameZH: "滴滴出行", nameEN: "DiDi",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "滴滴出行", developerEN: "DiDi",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "地图切片与出行活动缓存", bloatReasonEN: "Map tiles & promo caches",
            playbookTitleZH: "滴滴出行瘦身指引", playbookTitleEN: "DiDi Cleanup Guide",
            playbookStepsZH: "打开滴滴 →「我的」→「设置」→「清理缓存」。",
            playbookStepsEN: "Open DiDi → Mine → Settings → Clear Cache."
        ),
        .init(
            bundleID: "cn.12306.rails12306", nameZH: "铁路 12306", nameEN: "Railway 12306",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "中国铁道科学研究院", developerEN: "China Railway",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "车站大屏、广告图与出行资讯缓存", bloatReasonEN: "Station info & media caches",
            playbookTitleZH: "铁路 12306 瘦身指引", playbookTitleEN: "12306 Cleanup Guide",
            playbookStepsZH: "打开 12306 →「我的」→ 右上角「设置」→「清除缓存」，购票记录与乘车人均在云端。",
            playbookStepsEN: "Open 12306 → Mine → Settings → Clear Cache."
        ),
        .init(
            bundleID: "ctrip.wireless", nameZH: "携程旅行", nameEN: "Trip.com / Ctrip",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "携程集团", developerEN: "Trip.com Group",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "酒店高清实景图与攻略短视频缓存", bloatReasonEN: "Hotel gallery photos & travel videos",
            playbookTitleZH: "携程旅行瘦身指引", playbookTitleEN: "Ctrip Cleanup Guide",
            playbookStepsZH: "打开携程 →「我的」→「设置」→「清理缓存」。",
            playbookStepsEN: "Open Ctrip → Mine → Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.xiaomi.mihome", nameZH: "米家", nameEN: "Mi Home",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "小米科技", developerEN: "Xiaomi",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "智能家居设备插件包（几十款设备各占几十 MB）与摄像机回看缓存",
            bloatReasonEN: "Smart-device plugin bundles & camera playback caches",
            playbookTitleZH: "米家瘦身指引（清旧插件与摄像头缓存）", playbookTitleEN: "Mi Home Cleanup Guide",
            playbookStepsZH: "打开米家 →「我的」→「设置」→「清理缓存」→ 清理旧设备插件与摄像机缓存（所有设备绑定关系全在小米云端）。",
            playbookStepsEN: "Open Mi Home → Profile → Settings → Clear Cache (all paired smart devices stay in Xiaomi Cloud)."
        ),
        .init(
            bundleID: "com.midea.ai.appliances", nameZH: "美的美居", nameEN: "Midea SmartHome",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "美的集团", developerEN: "Midea",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "家电控制插件包与界面资源", bloatReasonEN: "Appliance plugin packages",
            playbookTitleZH: "美的美居瘦身指引", playbookTitleEN: "Midea Cleanup Guide",
            playbookStepsZH: "打开美的美居 →「我的」→「设置」→「清除缓存」，家电绑定均在云端保存。",
            playbookStepsEN: "Open Midea → Mine → Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.xiaopeng.XPeng", nameZH: "小鹏汽车", nameEN: "XPENG",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "小鹏汽车", developerEN: "XPENG",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "3D 车模资源与社区高清图缓存", bloatReasonEN: "3D vehicle assets & community media",
            playbookTitleZH: "小鹏汽车瘦身指引", playbookTitleEN: "XPENG Cleanup Guide",
            playbookStepsZH: "打开小鹏汽车 →「我的」→「设置」→「清理缓存」（注意：蓝牙钥匙重装后需重新配对，建议优先在 App 内清理缓存）。",
            playbookStepsEN: "Open XPENG → Mine → Settings → Clear Cache (avoid uninstalling if using Bluetooth Phone Key)."
        ),
        .init(
            bundleID: "com.teslamotors.TeslaApp", nameZH: "Tesla", nameEN: "Tesla",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "Tesla, Inc.", developerEN: "Tesla",
            dataSafety: .mixed, reinstallSafe: false,
            bloatReasonZH: "3D 车辆渲染资源与哨兵预览缓存", bloatReasonEN: "3D vehicle models & Sentry previews",
            playbookTitleZH: "Tesla 使用提醒", playbookTitleEN: "Tesla Storage Notice",
            playbookStepsZH: "由于 Tesla App 承担手机蓝牙车钥匙，不建议随意卸载；如无明显异常，保持原样即可。",
            playbookStepsEN: "Avoid uninstalling Tesla if Phone Key is active on this iPhone."
        ),
        .init(
            bundleID: "com.cainiao.wireless", nameZH: "菜鸟", nameEN: "Cainiao",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "菜鸟网络", developerEN: "Cainiao",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "包裹广告与寄件活动资源缓存", bloatReasonEN: "Promo & parcel page caches",
            playbookTitleZH: "菜鸟瘦身指引", playbookTitleEN: "Cainiao Cleanup Guide",
            playbookStepsZH: "打开菜鸟 →「我的」→「设置」→「清除缓存」。",
            playbookStepsEN: "Open Cainiao → Mine → Settings → Clear Cache."
        ),

        // MARK: - AI、效率与创作 (AI, Productivity & Creativity)
        .init(
            bundleID: "com.openai.chat", nameZH: "ChatGPT", nameEN: "ChatGPT",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "OpenAI", developerEN: "OpenAI",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "历史生成图片与语音对话缓存", bloatReasonEN: "Generated image & voice caches",
            playbookTitleZH: "ChatGPT 瘦身指引", playbookTitleEN: "ChatGPT Cleanup Guide",
            playbookStepsZH: "全部对话与自定义 GPT 均实时保存在 OpenAI 云端，若占用偏高直接卸载重装即可安全清零。",
            playbookStepsEN: "All chats & custom GPTs live in OpenAI Cloud — safe to reinstall anytime."
        ),
        .init(
            bundleID: "com.anthropic.claude", nameZH: "Claude", nameEN: "Claude",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Anthropic", developerEN: "Anthropic",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "长文档附件与预览缓存", bloatReasonEN: "Attachment preview caches",
            playbookTitleZH: "Claude 瘦身指引", playbookTitleEN: "Claude Cleanup Guide",
            playbookStepsZH: "对话与 Projects 全在云端，缓存较大时直接卸载重装完全安全。",
            playbookStepsEN: "All chats & Projects are cloud synced — safe to reinstall."
        ),
        .init(
            bundleID: "com.deepseek.chat", nameZH: "DeepSeek", nameEN: "DeepSeek",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "深度求索", developerEN: "DeepSeek",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "历史推理对话与上传文件缓存", bloatReasonEN: "Conversation & attachment caches",
            playbookTitleZH: "DeepSeek 瘦身指引", playbookTitleEN: "DeepSeek Cleanup Guide",
            playbookStepsZH: "全部对话记录均在账号云端保存，可直接清理或重装。",
            playbookStepsEN: "Cloud synced account — safe to reinstall."
        ),
        .init(
            bundleID: "ai.x.grok", nameZH: "Grok", nameEN: "Grok",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "xAI", developerEN: "xAI",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "生成图像与语音缓存", bloatReasonEN: "Generated image & voice caches",
            playbookTitleZH: "Grok 瘦身指引", playbookTitleEN: "Grok Cleanup Guide",
            playbookStepsZH: "全部记录均同步至 xAI 云端，必要时可安全重装。",
            playbookStepsEN: "Cloud synced to xAI — safe to reinstall."
        ),
        .init(
            bundleID: "com.larus.nova", nameZH: "豆包", nameEN: "Doubao AI",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "字节跳动", developerEN: "ByteDance",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "AI 语音包、生图缓存与智能体资源", bloatReasonEN: "AI voice & image generation caches",
            playbookTitleZH: "豆包瘦身指引", playbookTitleEN: "Doubao Cleanup Guide",
            playbookStepsZH: "打开豆包 →「设置」→「清除缓存」，所有对话与智能体均在云端保存。",
            playbookStepsEN: "Open Doubao → Settings → Clear Cache (cloud synced)."
        ),
        .init(
            bundleID: "com.moonshot.kimichat", nameZH: "Kimi 智能助手", nameEN: "Kimi AI",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "月之暗面", developerEN: "Moonshot AI",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "长文本 PDF/文档上传缓存", bloatReasonEN: "Uploaded document caches",
            playbookTitleZH: "Kimi 瘦身指引", playbookTitleEN: "Kimi Cleanup Guide",
            playbookStepsZH: "打开 Kimi → 侧栏「设置」→「清理缓存」，所有历史对话均在云端。",
            playbookStepsEN: "Open Kimi → Settings → Clear Cache (cloud synced)."
        ),
        .init(
            bundleID: "com.google.chrome.ios", nameZH: "Chrome", nameEN: "Google Chrome",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Google", developerEN: "Google",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "下载文件（支持在上方共享文档直接管理）与网页图片缓存",
            bloatReasonEN: "Downloaded files (manageable directly above!) & web cache",
            playbookTitleZH: "Chrome 瘦身指引（支持直接管文件）", playbookTitleEN: "Chrome Cleanup Guide",
            playbookStepsZH: "1. 上方「共享文档目录」可直接导出或删除 Chrome 下载的大文件；\n2. 在 Chrome 内点击「⋯」→「清除浏览数据」→ 勾选「缓存的图片和文件」。",
            playbookStepsEN: "1. Manage or delete downloaded files directly in Shared Documents above;\n2. In Chrome, tap '⋯' → Clear Browsing Data → Cached Images and Files."
        ),
        .init(
            bundleID: "com.microsoft.msedge", nameZH: "Microsoft Edge", nameEN: "Microsoft Edge",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Microsoft", developerEN: "Microsoft",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "网页缓存与下载文件", bloatReasonEN: "Web cache & downloads",
            playbookTitleZH: "Edge 瘦身指引", playbookTitleEN: "Edge Cleanup Guide",
            playbookStepsZH: "打开 Edge →「≡」→「设置」→「隐私和安全」→「清除浏览数据」→ 清除缓存图片和文件。",
            playbookStepsEN: "Open Edge → Settings → Privacy & Security → Clear Browsing Data."
        ),
        .init(
            bundleID: "notion.id", nameZH: "Notion", nameEN: "Notion",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Notion Labs", developerEN: "Notion",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "本地页面离线缓存与图片资源", bloatReasonEN: "Offline page & image caches",
            playbookTitleZH: "Notion 瘦身指引", playbookTitleEN: "Notion Cleanup Guide",
            playbookStepsZH: "全部文档实时云同步，缓存过大时在侧栏或通过卸载重装即可瞬间清零。",
            playbookStepsEN: "100% cloud synced — reinstall anytime to reclaim local cache."
        ),
        .init(
            bundleID: "com.kingsoft.www.office.wpsoffice", nameZH: "WPS Office", nameEN: "WPS Office",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "金山办公", developerEN: "Kingsoft",
            dataSafety: .mixed, reinstallSafe: false,
            bloatReasonZH: "本地打开过的 PPT/PDF 副本与字体模板缓存",
            bloatReasonEN: "Local PPT/PDF copies & font template caches",
            playbookTitleZH: "WPS 安全瘦身指引（注意先核对本地文档）", playbookTitleEN: "WPS Safe Cleanup Guide",
            playbookStepsZH: "打开 WPS →「我」→「设置」→「清理缓存」；卸载前务必确认「仅存本机」的文档已上传至 WPS 云文档。",
            playbookStepsEN: "Open WPS → Me → Settings → Clear Cache. Confirm local-only docs are synced before uninstalling."
        ),
        .init(
            bundleID: "com.ucweb.iphone.lowversion", nameZH: "夸克", nameEN: "Quark",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "阿里巴巴", developerEN: "Alibaba",
            dataSafety: .mixed, reinstallSafe: false,
            bloatReasonZH: "网盘离线下载大视频与网页缓存",
            bloatReasonEN: "Offline cloud-drive videos & browser cache",
            playbookTitleZH: "夸克瘦身指引", playbookTitleEN: "Quark Cleanup Guide",
            playbookStepsZH: "打开夸克 →「网盘」→「传输列表/离线缓存」删除已看完的大文件，再进「设置」→「清理缓存」。",
            playbookStepsEN: "Open Quark → Drive → Offline cache to clear big videos, then Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.baidu.netdisk", nameZH: "百度网盘", nameEN: "Baidu Netdisk",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "百度", developerEN: "Baidu",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线下载到本地的文件与在线播放高清视频缓存",
            bloatReasonEN: "Downloaded local files & HD playback caches",
            playbookTitleZH: "百度网盘瘦身指引", playbookTitleEN: "Baidu Netdisk Cleanup Guide",
            playbookStepsZH: "打开百度网盘 →「我的」→「设置」→「清理缓存」与「清理已下载的本地文件」（云端原文件不受影响）。",
            playbookStepsEN: "Open Baidu Netdisk → Mine → Settings → Clear Cache & local downloads (cloud files remain intact)."
        ),
        .init(
            bundleID: "com.alicloud.smartdrive", nameZH: "阿里云盘", nameEN: "Aliyun Drive",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "阿里云", developerEN: "Alibaba Cloud",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线高清视频与相册缩略图缓存", bloatReasonEN: "Offline videos & thumbnail caches",
            playbookTitleZH: "阿里云盘瘦身指引", playbookTitleEN: "Aliyun Drive Cleanup Guide",
            playbookStepsZH: "打开阿里云盘 → 头像 →「设置」→「清理缓存」及「传输列表」本地文件，云端原文件安全不动。",
            playbookStepsEN: "Open Aliyun Drive → Avatar → Settings → Clear Cache (cloud files untouched)."
        ),
        .init(
            bundleID: "com.google.Drive", nameZH: "Google 云端硬盘", nameEN: "Google Drive",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Google", developerEN: "Google",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线可用文件与大文档预览缓存", bloatReasonEN: "Offline files & document preview cache",
            playbookTitleZH: "Google Drive 瘦身指引", playbookTitleEN: "Google Drive Cleanup Guide",
            playbookStepsZH: "打开 Google Drive →「≡」→「Settings」→「Clear cache」。",
            playbookStepsEN: "Open Google Drive → Menu → Settings → Clear cache."
        ),
        .init(
            bundleID: "com.microsoft.skydrive", nameZH: "OneDrive", nameEN: "OneDrive",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Microsoft", developerEN: "Microsoft",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线文件与缩略图缓存", bloatReasonEN: "Offline files & thumbnail cache",
            playbookTitleZH: "OneDrive 瘦身指引", playbookTitleEN: "OneDrive Cleanup Guide",
            playbookStepsZH: "打开 OneDrive → 头像 →「Settings」→「Clear Account Cache」。",
            playbookStepsEN: "Open OneDrive → Avatar → Settings → Clear Account Cache."
        ),
        .init(
            bundleID: "com.tencent.weread", nameZH: "微信读书", nameEN: "WeRead",
            categoryZH: "摄影与阅读", categoryEN: "Reading & Media",
            developerZH: "腾讯科技", developerEN: "Tencent",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "已下载电子书包、AI 听书音频与高清插图缓存",
            bloatReasonEN: "Downloaded ebooks, AI audio & illustration caches",
            playbookTitleZH: "微信读书瘦身指引", playbookTitleEN: "WeRead Cleanup Guide",
            playbookStepsZH: "打开微信读书 →「我」→「设置」→「清理缓存」，书架、划线与笔记全在云端同步。",
            playbookStepsEN: "Open WeRead → Me → Settings → Clear Cache (highlights & notes are cloud synced)."
        ),
        .init(
            bundleID: "com.qidian.QDReaderAppStore", nameZH: "起点读书", nameEN: "Qidian Reader",
            categoryZH: "摄影与阅读", categoryEN: "Reading & Media",
            developerZH: "阅文集团", developerEN: "China Literature",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线章节与有声听书缓存", bloatReasonEN: "Offline chapters & audiobook caches",
            playbookTitleZH: "起点读书瘦身指引", playbookTitleEN: "Qidian Cleanup Guide",
            playbookStepsZH: "打开起点读书 →「我」→「设置」→「清理缓存」，书架与订阅章节全在云端。",
            playbookStepsEN: "Open Qidian → Me → Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.dragon.read", nameZH: "番茄免费小说", nameEN: "Tomato Novel",
            categoryZH: "摄影与阅读", categoryEN: "Reading & Media",
            developerZH: "字节跳动", developerEN: "ByteDance",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "听书音频与短剧视频缓存", bloatReasonEN: "Audiobook & short drama caches",
            playbookTitleZH: "番茄小说瘦身指引", playbookTitleEN: "Tomato Novel Cleanup Guide",
            playbookStepsZH: "打开番茄小说 →「我的」→「设置」→「清理缓存」。",
            playbookStepsEN: "Open Tomato Novel → Mine → Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.lemon.lv", nameZH: "剪映", nameEN: "CapCut / Jianying",
            categoryZH: "摄影与创作", categoryEN: "Photo & Video Editing",
            developerZH: "字节跳动", developerEN: "ByteDance",
            dataSafety: .localOnly, reinstallSafe: false,
            bloatReasonZH: "本地视频剪辑草稿工程、代理素材与特效包（极易占 5–20 GB）",
            bloatReasonEN: "Local editing drafts, proxy clips & effect packs (often 5–20 GB)",
            playbookTitleZH: "剪映安全瘦身指引（严禁直接卸载，先清旧草稿！）", playbookTitleEN: "CapCut Safe Cleanup Guide (Check Drafts First!)",
            playbookStepsZH: "1. 打开剪映首页「本地草稿」，删除已经导出的旧视频工程（最立竿见影！）；\n2. 点击右上角「设置」→「清理缓存」清空特效素材包；\n3. 切勿在未导出重要工程前直接卸载。",
            playbookStepsEN: "1. Delete finished projects in Local Drafts (reclaims multiple GBs instantly);\n2. Open Settings → Clear Cache for effect packs;\n3. Do NOT uninstall before exporting needed drafts."
        ),
        .init(
            bundleID: "com.lemon.lvoverseas", nameZH: "CapCut", nameEN: "CapCut",
            categoryZH: "摄影与创作", categoryEN: "Photo & Video Editing",
            developerZH: "ByteDance", developerEN: "ByteDance",
            dataSafety: .localOnly, reinstallSafe: false,
            bloatReasonZH: "本地视频剪辑工程与代理视频缓存",
            bloatReasonEN: "Local video projects & proxy caches",
            playbookTitleZH: "CapCut 安全瘦身指引", playbookTitleEN: "CapCut Safe Cleanup Guide",
            playbookStepsZH: "在 CapCut 首页删除已导出完成的旧草稿工程，并进入 Settings → Clear cache。",
            playbookStepsEN: "Delete completed drafts on Home, then tap Settings → Clear cache."
        ),
        .init(
            bundleID: "com.xt.retouch", nameZH: "醒图", nameEN: "Xingtu",
            categoryZH: "摄影与创作", categoryEN: "Photo & Video Editing",
            developerZH: "字节跳动", developerEN: "ByteDance",
            dataSafety: .mixed, reinstallSafe: true,
            bloatReasonZH: "滤镜贴纸包与修图历史缓存", bloatReasonEN: "Filter packs & edit history caches",
            playbookTitleZH: "醒图瘦身指引", playbookTitleEN: "Xingtu Cleanup Guide",
            playbookStepsZH: "打开醒图 → 右上角「设置」→「清除缓存」（已保存成片在系统相册中不受影响）。",
            playbookStepsEN: "Open Xingtu → Settings → Clear Cache (exported photos stay in Photos)."
        ),
        .init(
            bundleID: "com.meitu.mtxx", nameZH: "美图秀秀", nameEN: "Meitu",
            categoryZH: "摄影与创作", categoryEN: "Photo & Video Editing",
            developerZH: "美图公司", developerEN: "Meitu",
            dataSafety: .mixed, reinstallSafe: true,
            bloatReasonZH: "AI 修图模型包与滤镜贴纸缓存", bloatReasonEN: "AI retouch models & sticker packs",
            playbookTitleZH: "美图秀秀瘦身指引", playbookTitleEN: "Meitu Cleanup Guide",
            playbookStepsZH: "打开美图秀秀 →「我」→「设置」→「清理缓存」。",
            playbookStepsEN: "Open Meitu → Me → Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.adobe.lrmobilephone", nameZH: "Adobe Lightroom", nameEN: "Adobe Lightroom",
            categoryZH: "摄影与创作", categoryEN: "Photo & Video Editing",
            developerZH: "Adobe", developerEN: "Adobe",
            dataSafety: .mixed, reinstallSafe: false,
            bloatReasonZH: "RAW 原片智能预览与本地编辑缓存", bloatReasonEN: "RAW smart previews & local edit cache",
            playbookTitleZH: "Lightroom 安全瘦身指引", playbookTitleEN: "Lightroom Cleanup Guide",
            playbookStepsZH: "打开 Lightroom → 确认右上角云朵已同步完成 →「Settings」→「Local Storage」→ 点击「Clear Cache」。",
            playbookStepsEN: "Confirm Cloud Sync is complete → Settings → Local Storage → Clear Cache."
        ),

        // MARK: - 主流大型手游 (Games)
        .init(
            bundleID: "com.tencent.smoba", nameZH: "王者荣耀", nameEN: "Honor of Kings",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "腾讯天美", developerEN: "Tencent TiMi",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "英雄高清皮肤资源包、局内录像与赛季扩展包（常达 12–20 GB）",
            bloatReasonEN: "HD hero skins, replays & season expansion packs (12–20 GB)",
            playbookTitleZH: "王者荣耀瘦身指引（清资源包）", playbookTitleEN: "Honor of Kings Cleanup Guide",
            playbookStepsZH: "打开王者荣耀 → 右上角「设置」→「资源管理 / 下载管理」→ 清理不常用模式与高画质皮肤扩展包；账号与段位全在云端，退坑或换季直接卸载重装最清爽。",
            playbookStepsEN: "Open Settings → Resource Management to delete unused mode/skin packs, or reinstall safely (account is cloud synced)."
        ),
        .init(
            bundleID: "com.tencent.tmgp.pubgmhd", nameZH: "和平精英", nameEN: "Peacekeeper Elite",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "腾讯光子", developerEN: "Tencent Lightspeed",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "多张大型地图资源包与服饰模型（常达 15–25 GB）",
            bloatReasonEN: "Multiple HD maps & outfit packs (15–25 GB)",
            playbookTitleZH: "和平精英瘦身指引", playbookTitleEN: "Peacekeeper Elite Cleanup Guide",
            playbookStepsZH: "在游戏大厅点击「下载中心」→「资源清理」删除不常玩的地图与旧赛季服饰包；全部账号资产均在云端。",
            playbookStepsEN: "Open Download Center → Clean Resources to remove unused maps/outfits (cloud synced)."
        ),
        .init(
            bundleID: "com.miHoYo.Yuanshen", nameZH: "原神", nameEN: "Genshin Impact",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "米哈游", developerEN: "HoYoverse",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "历史主线任务过场动画与多国语音包（常达 25–35 GB）",
            bloatReasonEN: "Completed quest cinematics & extra voice-over packs (25–35 GB)",
            playbookTitleZH: "原神瘦身指引（清理过往任务资源，立省 5–10 GB！）", playbookTitleEN: "Genshin Impact Cleanup Guide (Save 5–10 GB!)",
            playbookStepsZH: "打开原神 → 派蒙菜单 →「设置」→「资源」→ 点击「过往任务资源管理」一键卸载已完成剧情资源，并移除不需要的外语语音包。",
            playbookStepsEN: "Open Paimon Menu → Settings → Resources → Past Quest Resource Management to uninstall completed quest data & extra voice packs."
        ),
        .init(
            bundleID: "com.miHoYo.hkrpg", nameZH: "崩坏：星穹铁道", nameEN: "Honkai: Star Rail",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "米哈游", developerEN: "HoYoverse",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "过往开拓任务剧情与语音包（常达 20–30 GB）",
            bloatReasonEN: "Past Trailblaze quest cinematics & voice packs (20–30 GB)",
            playbookTitleZH: "星穹铁道瘦身指引", playbookTitleEN: "Honkai: Star Rail Cleanup Guide",
            playbookStepsZH: "打开游戏 →「手机菜单」→「设置」→「账号/资源管理」→ 清理过往任务资源与冗余语音包。",
            playbookStepsEN: "Open Settings → Resources → Remove Past Mission Resources & unused voice packs."
        ),
        .init(
            bundleID: "com.miHoYo.Nap", nameZH: "绝区零", nameEN: "Zenless Zone Zero",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "米哈游", developerEN: "HoYoverse",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "高精度动画与旧版本剧情资源", bloatReasonEN: "HD cutscenes & past chapter assets",
            playbookTitleZH: "绝区零瘦身指引", playbookTitleEN: "Zenless Zone Zero Cleanup Guide",
            playbookStepsZH: "在游戏「设置 → 存储空间管理」中清理过往剧情资源与多余语音包；账号全在米哈游云端。",
            playbookStepsEN: "Open Settings → Storage Management to clear completed chapter assets (cloud synced)."
        ),
        .init(
            bundleID: "com.tencent.jkchess", nameZH: "金铲铲之战", nameEN: "Golden Spatula",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "腾讯游戏", developerEN: "Tencent Games",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "多赛季棋盘、小小英雄特效与扩展包",
            bloatReasonEN: "Multi-season arenas & tactician effect packs",
            playbookTitleZH: "金铲铲之战瘦身指引", playbookTitleEN: "Golden Spatula Cleanup Guide",
            playbookStepsZH: "进入游戏「设置 → 资源管理」清理旧赛季资源包，账号全在云端，重装安全。",
            playbookStepsEN: "Open Settings → Resource Management to remove past season packs (cloud synced)."
        ),
        .init(
            bundleID: "com.tencent.lolm", nameZH: "英雄联盟手游", nameEN: "League of Legends: Wild Rift",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "拳头 / 腾讯", developerEN: "Riot Games / Tencent",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "高清皮肤与版本热更包", bloatReasonEN: "HD skins & patch bundles",
            playbookTitleZH: "英雄联盟手游瘦身指引", playbookTitleEN: "Wild Rift Cleanup Guide",
            playbookStepsZH: "在游戏内清理多余回放与资源包，或直接卸载重装清空历史残留补丁。",
            playbookStepsEN: "Clear replays/extra assets in-game or reinstall safely to flush legacy patches."
        ),
        .init(
            bundleID: "com.netease.party", nameZH: "蛋仔派对", nameEN: "Eggy Party",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "网易游戏", developerEN: "NetEase Games",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "玩家自制地图缓存与派对皮肤资源",
            bloatReasonEN: "User-generated map caches & outfits",
            playbookTitleZH: "蛋仔派对瘦身指引", playbookTitleEN: "Eggy Party Cleanup Guide",
            playbookStepsZH: "在游戏「设置 → 清理缓存」中清空历史游玩过的乐园地图缓存。",
            playbookStepsEN: "Open Settings → Clear Cache to remove cached custom maps."
        ),

        // MARK: - 全球热门社交与通讯 (Global Social & Messaging)
        .init(
            bundleID: "com.zhiliaoapp.musically", nameZH: "TikTok", nameEN: "TikTok",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "ByteDance", developerEN: "ByteDance",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "For You 短视频预加载缓存、滤镜特效与离线下载",
            bloatReasonEN: "For You video preloads, effect packs & offline downloads",
            playbookTitleZH: "TikTok 极速瘦身指引", playbookTitleEN: "TikTok Quick Storage Cleanup",
            playbookStepsZH: "打开 TikTok →「Profile」→ 右上角「≡」→「Settings and privacy」→「Free up space」→ 分别点击清除 Cache 与 Downloads（注意检查未发布的本地 Drafts）。",
            playbookStepsEN: "Open TikTok → Profile → Menu (≡) → Settings and privacy → Free up space → Clear Cache and Downloads (keep an eye on unpublished local Drafts)."
        ),
        .init(
            bundleID: "com.facebook.Facebook", nameZH: "Facebook", nameEN: "Facebook",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Meta", developerEN: "Meta",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "内置浏览器缓存、Reels 视频流与图片缓存",
            bloatReasonEN: "In-app browser cache, Reels video preloads & feed media",
            playbookTitleZH: "Facebook 瘦身指引", playbookTitleEN: "Facebook Cleanup Guide",
            playbookStepsZH: "打开 Facebook →「Menu」→「Settings & privacy」→「Settings」→「Browser」→ 清除浏览数据；若体积仍超 1.5 GB，直接卸载重装最彻底。",
            playbookStepsEN: "Open Facebook → Menu → Settings → Browser → Clear browsing data; or reinstall cleanly to flush all cached feed media."
        ),
        .init(
            bundleID: "com.facebook.Messenger", nameZH: "Messenger", nameEN: "Messenger",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Meta", developerEN: "Meta",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "聊天照片、语音与动图贴纸缓存", bloatReasonEN: "Chat media, voice clips & sticker caches",
            playbookTitleZH: "Messenger 瘦身指引", playbookTitleEN: "Messenger Cleanup Guide",
            playbookStepsZH: "聊天记录均同步至 Meta 账号云端，缓存偏大时直接卸载重装即可安全释放空间。",
            playbookStepsEN: "Chats sync to your Meta account — reinstall anytime to clear accumulated media cache."
        ),
        .init(
            bundleID: "com.toyopagroup.picaboo", nameZH: "Snapchat", nameEN: "Snapchat",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Snap Inc.", developerEN: "Snap Inc.",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "AR Lenses 滤镜包、Stories 与 Spotlight 视频缓存",
            bloatReasonEN: "AR Lenses, Stories & Spotlight video caches",
            playbookTitleZH: "Snapchat 瘦身指引", playbookTitleEN: "Snapchat Cleanup Guide",
            playbookStepsZH: "打开 Snapchat → 头像 → 右上角齿轮「Settings」→ 滑到底部「Clear Data」→ 点击「Clear Cache」（不会删除 Memories 云端记忆）。",
            playbookStepsEN: "Open Snapchat → Profile → Settings → Clear Data → Clear Cache (Memories stay safely in the cloud)."
        ),
        .init(
            bundleID: "com.reddit.Reddit", nameZH: "Reddit", nameEN: "Reddit",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Reddit Inc.", developerEN: "Reddit",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "子版块高清图片、GIF 与视频流缓存",
            bloatReasonEN: "Subreddit high-res images, GIFs & video feed caches",
            playbookTitleZH: "Reddit 瘦身指引", playbookTitleEN: "Reddit Cleanup Guide",
            playbookStepsZH: "打开 Reddit → 右上角头像 →「Settings」→ 底部点击「Clear local history」；或直接卸载重装立即清零数 GB 媒体缓存。",
            playbookStepsEN: "Open Reddit → Avatar → Settings → Clear local history, or reinstall cleanly to flush multi-GB media cache."
        ),
        .init(
            bundleID: "com.linkedin.LinkedIn", nameZH: "LinkedIn (领英)", nameEN: "LinkedIn",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Microsoft / LinkedIn", developerEN: "LinkedIn",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "职场动态视频、PDF 幻灯片与头像缓存",
            bloatReasonEN: "Feed videos, document carousels & profile image caches",
            playbookTitleZH: "LinkedIn 瘦身指引", playbookTitleEN: "LinkedIn Cleanup Guide",
            playbookStepsZH: "所有简历、人脉与消息全在云端，缓存超过 1 GB 时直接卸载重装完全安全。",
            playbookStepsEN: "100% cloud synced — reinstall anytime if cached media exceeds 1 GB."
        ),
        .init(
            bundleID: "org.whispersystems.signal", nameZH: "Signal", nameEN: "Signal",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Signal Messenger", developerEN: "Signal Foundation",
            dataSafety: .localOnly, reinstallSafe: false,
            bloatReasonZH: "端到端加密本地聊天媒体与附件（无云端聊天备份！）",
            bloatReasonEN: "End-to-end encrypted local media & attachments (no cloud chat backup!)",
            playbookTitleZH: "Signal 安全瘦身指引（严禁直接卸载！）", playbookTitleEN: "Signal Safe Cleanup (Do NOT Uninstall!)",
            playbookStepsZH: "Signal 不在云端保存聊天记录！打开 Signal → 头像 →「Settings」→「Data Usage」→「Storage」→ 按体积清理大视频与旧图片附件。",
            playbookStepsEN: "Signal stores messages ONLY on device! Open Signal → Settings → Data Usage → Storage → Review and delete large media attachments."
        ),
        .init(
            bundleID: "com.viber", nameZH: "Viber", nameEN: "Viber",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Rakuten Viber", developerEN: "Rakuten Viber",
            dataSafety: .mixed, reinstallSafe: false,
            bloatReasonZH: "群聊图片视频与贴纸包", bloatReasonEN: "Chat media & sticker packs",
            playbookTitleZH: "Viber 安全瘦身指引", playbookTitleEN: "Viber Safe Cleanup Guide",
            playbookStepsZH: "打开 Viber →「More」→「Settings」→「Storage」→ 清理缓存与不需要的大视频，卸载前请先确认 iCloud 备份。",
            playbookStepsEN: "Open Viber → More → Settings → Storage → Clear cache; confirm iCloud backup before uninstalling."
        ),
        .init(
            bundleID: "com.iwilab.KakaoTalk", nameZH: "KakaoTalk", nameEN: "KakaoTalk",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Kakao Corp.", developerEN: "Kakao",
            dataSafety: .localOnly, reinstallSafe: false,
            bloatReasonZH: "聊天照片、视频与表情包本地缓存", bloatReasonEN: "Chat photos, videos & emoticon caches",
            playbookTitleZH: "KakaoTalk 安全瘦身指引（先清缓存）", playbookTitleEN: "KakaoTalk Safe Cleanup Guide",
            playbookStepsZH: "打开 KakaoTalk →「Settings」→「App Management」→「Storage」→ 点击「Clear Cache Data」（不影响文字聊天记录）。",
            playbookStepsEN: "Open KakaoTalk → Settings → App Management → Storage → Clear Cache Data (preserves chat history)."
        ),
        .init(
            bundleID: "com.pinterest", nameZH: "Pinterest", nameEN: "Pinterest",
            categoryZH: "社交与通讯", categoryEN: "Social & Messaging",
            developerZH: "Pinterest, Inc.", developerEN: "Pinterest",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "海量高清灵感图集与 Idea Pins 视频缓存",
            bloatReasonEN: "High-res pin boards & Idea Pins video caches",
            playbookTitleZH: "Pinterest 瘦身指引", playbookTitleEN: "Pinterest Cleanup Guide",
            playbookStepsZH: "打开 Pinterest → 头像 →「Settings」→「Account management」→「Clear app cache」，所有图板均在云端。",
            playbookStepsEN: "Open Pinterest → Profile → Settings → Account management → Clear app cache."
        ),

        // MARK: - 全球热门影音与流媒体 (Global Streaming & Audio)
        .init(
            bundleID: "com.disney.disneyplus", nameZH: "Disney+", nameEN: "Disney+",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "Disney", developerEN: "Disney",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线下载的高清电影与剧集", bloatReasonEN: "Offline downloaded movies & series",
            playbookTitleZH: "Disney+ 瘦身指引", playbookTitleEN: "Disney+ Cleanup Guide",
            playbookStepsZH: "打开 Disney+ → 底部「Downloads」→ 删除已看完的离线电影或剧集。",
            playbookStepsEN: "Open Disney+ → Downloads tab → Delete watched movies and episodes."
        ),
        .init(
            bundleID: "com.amazon.aiv.AIVApp", nameZH: "Prime Video", nameEN: "Amazon Prime Video",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "Amazon", developerEN: "Amazon",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线剧集与自动下载缓存", bloatReasonEN: "Offline episodes & auto-downloads",
            playbookTitleZH: "Prime Video 瘦身指引", playbookTitleEN: "Prime Video Cleanup Guide",
            playbookStepsZH: "打开 Prime Video →「Downloads」删除已看剧集，并在 Settings → Stream & Download 中调整下载画质。",
            playbookStepsEN: "Open Prime Video → Downloads → Delete watched titles."
        ),
        .init(
            bundleID: "com.hbo.hbonow", nameZH: "Max (HBO)", nameEN: "Max",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "Warner Bros. Discovery", developerEN: "Warner Bros. Discovery",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线 1080p/4K 剧集下载", bloatReasonEN: "Offline HD/4K downloaded series",
            playbookTitleZH: "Max 瘦身指引", playbookTitleEN: "Max Cleanup Guide",
            playbookStepsZH: "打开 Max →「Downloads」清理已观看的剧集即可立腾数 GB。",
            playbookStepsEN: "Open Max → Downloads → Remove watched series."
        ),
        .init(
            bundleID: "com.hulu.plus", nameZH: "Hulu", nameEN: "Hulu",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "Hulu / Disney", developerEN: "Hulu",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线下载剧集与缓存", bloatReasonEN: "Offline episodes & buffer cache",
            playbookTitleZH: "Hulu 瘦身指引", playbookTitleEN: "Hulu Cleanup Guide",
            playbookStepsZH: "打开 Hulu →「Downloads」删除旧下载剧集。",
            playbookStepsEN: "Open Hulu → Downloads → Delete watched episodes."
        ),
        .init(
            bundleID: "tv.twitch", nameZH: "Twitch", nameEN: "Twitch",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "Twitch / Amazon", developerEN: "Twitch",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "直播回放 VOD 切片与表情动图缓存",
            bloatReasonEN: "VOD clips, channel emotes & stream buffer caches",
            playbookTitleZH: "Twitch 瘦身指引", playbookTitleEN: "Twitch Cleanup Guide",
            playbookStepsZH: "账号订阅全在云端，缓存较大时直接卸载重装最快捷。",
            playbookStepsEN: "All follows & subs are cloud synced — reinstall cleanly if cache balloons."
        ),
        .init(
            bundleID: "com.soundcloud.TouchApp", nameZH: "SoundCloud", nameEN: "SoundCloud",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "SoundCloud", developerEN: "SoundCloud",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线曲库与高码率音频流缓存", bloatReasonEN: "Offline tracks & audio stream cache",
            playbookTitleZH: "SoundCloud 瘦身指引", playbookTitleEN: "SoundCloud Cleanup Guide",
            playbookStepsZH: "打开 SoundCloud →「Library」→「Settings」→「Offline Listening」管理已下载曲目或清除缓存。",
            playbookStepsEN: "Open SoundCloud → Library → Settings → Offline Listening → Clear cache."
        ),
        .init(
            bundleID: "com.google.ios.youtubemusic", nameZH: "YouTube Music", nameEN: "YouTube Music",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "Google", developerEN: "Google",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "Smart Downloads 自动离线缓存歌单与 MV",
            bloatReasonEN: "Smart Downloads offline playlists & music videos",
            playbookTitleZH: "YouTube Music 瘦身指引", playbookTitleEN: "YouTube Music Cleanup Guide",
            playbookStepsZH: "打开 YouTube Music → 头像 →「Settings」→「Downloads & storage」→ 调低 Smart Downloads 歌曲上限或清除下载。",
            playbookStepsEN: "Open YouTube Music → Avatar → Settings → Downloads & storage → Clear downloads or lower Smart Downloads cap."
        ),
        .init(
            bundleID: "com.audible.iphone", nameZH: "Audible", nameEN: "Audible",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "Amazon / Audible", developerEN: "Audible",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "已下载的高音质长篇有声书（每本 300 MB–1 GB）",
            bloatReasonEN: "Downloaded high-quality audiobooks (300 MB–1 GB each)",
            playbookTitleZH: "Audible 瘦身指引", playbookTitleEN: "Audible Cleanup Guide",
            playbookStepsZH: "打开 Audible →「Library」→ 对已听完的有声书点「⋯」→「Remove from Device」（书库永久保留在亚马逊云端，随时可重新下载）。",
            playbookStepsEN: "Open Audible → Library → Tap '⋯' on finished titles → 'Remove from Device' (always stays in your cloud library)."
        ),
        .init(
            bundleID: "com.plexapp.plex", nameZH: "Plex", nameEN: "Plex",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "Plex, Inc.", developerEN: "Plex",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "从家庭 NAS 离线同步的高码率电影与海报缓存",
            bloatReasonEN: "Synced offline movies from home server & poster cache",
            playbookTitleZH: "Plex 瘦身指引", playbookTitleEN: "Plex Cleanup Guide",
            playbookStepsZH: "打开 Plex →「Downloads」删除已看完的本地同步影片，并在 Settings → Advanced 清理图片缓存。",
            playbookStepsEN: "Open Plex → Downloads → Delete watched synced media; Settings → Advanced → Clear image cache."
        ),
        .init(
            bundleID: "com.vimeo.Vimeo", nameZH: "Vimeo", nameEN: "Vimeo",
            categoryZH: "影音与直播", categoryEN: "Video & Music",
            developerZH: "Vimeo", developerEN: "Vimeo",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线高清视频与播放缓存", bloatReasonEN: "Offline HD videos & playback cache",
            playbookTitleZH: "Vimeo 瘦身指引", playbookTitleEN: "Vimeo Cleanup Guide",
            playbookStepsZH: "在 Vimeo 清理已下载的离线视频，云端作品库不受影响。",
            playbookStepsEN: "Remove offline videos in Vimeo; cloud library remains intact."
        ),

        // MARK: - 全球热门电商、外卖与金融 (Global Shopping, Delivery & Finance)
        .init(
            bundleID: "com.amazon.Amazon", nameZH: "Amazon", nameEN: "Amazon Shopping",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "Amazon", developerEN: "Amazon",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "商品高清图、AR 预览模型与直播缓存",
            bloatReasonEN: "Product galleries, AR previews & live video caches",
            playbookTitleZH: "Amazon 瘦身指引", playbookTitleEN: "Amazon Shopping Cleanup Guide",
            playbookStepsZH: "所有订单与购物车全在亚马逊云端，若缓存超过 1 GB 直接卸载重装即可瞬间瘦身。",
            playbookStepsEN: "Orders & cart are 100% cloud synced — reinstall cleanly if cached images exceed 1 GB."
        ),
        .init(
            bundleID: "com.ebay.iphone", nameZH: "eBay", nameEN: "eBay",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "eBay Inc.", developerEN: "eBay",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "浏览商品高清图片缓存", bloatReasonEN: "Browsed listing image cache",
            playbookTitleZH: "eBay 瘦身指引", playbookTitleEN: "eBay Cleanup Guide",
            playbookStepsZH: "账户数据全在云端，占用偏高时可安全卸载重装。",
            playbookStepsEN: "Fully cloud synced — safe to reinstall anytime."
        ),
        .init(
            bundleID: "com.einnovation.temu", nameZH: "Temu", nameEN: "Temu",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "Whaleco / Temu", developerEN: "Temu",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "商品流图片、互动游戏素材与促销缓存",
            bloatReasonEN: "Product feed imagery, mini-game assets & promo caches",
            playbookTitleZH: "Temu 瘦身指引", playbookTitleEN: "Temu Cleanup Guide",
            playbookStepsZH: "打开 Temu →「You」→「Settings」→「Clear cache」，或直接卸载重装。",
            playbookStepsEN: "Open Temu → You → Settings → Clear cache, or reinstall safely."
        ),
        .init(
            bundleID: "com.zzkko", nameZH: "SHEIN", nameEN: "SHEIN",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "SHEIN", developerEN: "SHEIN",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "海量服饰高清图与买家秀图片缓存",
            bloatReasonEN: "Fashion lookbook & review photo caches",
            playbookTitleZH: "SHEIN 瘦身指引", playbookTitleEN: "SHEIN Cleanup Guide",
            playbookStepsZH: "打开 SHEIN →「Me」→「Settings」→「Clear Cache」。",
            playbookStepsEN: "Open SHEIN → Me → Settings → Clear Cache."
        ),
        .init(
            bundleID: "com.ubercab.UberEats", nameZH: "Uber Eats", nameEN: "Uber Eats",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "Uber Technologies", developerEN: "Uber",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "餐厅菜单图片与地图缓存", bloatReasonEN: "Menu photos & map caches",
            playbookTitleZH: "Uber Eats 瘦身指引", playbookTitleEN: "Uber Eats Cleanup Guide",
            playbookStepsZH: "订单与账户均在云端，缓存较大时可安全卸载重装。",
            playbookStepsEN: "Fully cloud synced — safe to reinstall anytime."
        ),
        .init(
            bundleID: "doordash.DoorDashConsumer", nameZH: "DoorDash", nameEN: "DoorDash",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "DoorDash, Inc.", developerEN: "DoorDash",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "商家菜品高清图缓存", bloatReasonEN: "Restaurant menu image cache",
            playbookTitleZH: "DoorDash 瘦身指引", playbookTitleEN: "DoorDash Cleanup Guide",
            playbookStepsZH: "所有订单与 DashPass 均在云端，可安全卸载重装清缓存。",
            playbookStepsEN: "Cloud synced — safe to reinstall to clear cache."
        ),
        .init(
            bundleID: "com.yourcompany.PPClient", nameZH: "PayPal", nameEN: "PayPal",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "PayPal, Inc.", developerEN: "PayPal",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "WebView 账单与活动页缓存", bloatReasonEN: "WebView & offer caches",
            playbookTitleZH: "PayPal 瘦身指引", playbookTitleEN: "PayPal Cleanup Guide",
            playbookStepsZH: "资产与账单全在云端，如占用异常偏高可安全重装。",
            playbookStepsEN: "All balances & history live in the cloud — safe to reinstall."
        ),
        .init(
            bundleID: "com.squareup.cash", nameZH: "Cash App", nameEN: "Cash App",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "Block, Inc.", developerEN: "Block",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "交易视图与卡片资源缓存", bloatReasonEN: "Card & transaction UI caches",
            playbookTitleZH: "Cash App 瘦身指引", playbookTitleEN: "Cash App Cleanup Guide",
            playbookStepsZH: "账户与余额均在云端保存，重装前确认已绑定邮箱/手机号即可。",
            playbookStepsEN: "Cloud synced — confirm recovery email/phone before reinstalling."
        ),
        .init(
            bundleID: "net.kortina.labs.Venmo", nameZH: "Venmo", nameEN: "Venmo",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "PayPal / Venmo", developerEN: "Venmo",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "社交转账流头像与表情缓存", bloatReasonEN: "Social feed avatar & media caches",
            playbookTitleZH: "Venmo 瘦身指引", playbookTitleEN: "Venmo Cleanup Guide",
            playbookStepsZH: "余额与账单全在云端，可安全卸载重装释放缓存。",
            playbookStepsEN: "Cloud synced — safe to reinstall to clear cache."
        ),
        .init(
            bundleID: "com.revolut.revolut", nameZH: "Revolut", nameEN: "Revolut",
            categoryZH: "购物与金融", categoryEN: "Shopping & Finance",
            developerZH: "Revolut Ltd", developerEN: "Revolut",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "金融仪表盘与旅行/商城模块缓存", bloatReasonEN: "Financial dashboard & web asset caches",
            playbookTitleZH: "Revolut 瘦身指引", playbookTitleEN: "Revolut Cleanup Guide",
            playbookStepsZH: "所有账户与卡片信息均在云端，必要时可安全重装。",
            playbookStepsEN: "All accounts & cards live in Revolut Cloud — safe to reinstall."
        ),

        // MARK: - 全球热门出行与导航 (Global Maps, Travel & Fitness)
        .init(
            bundleID: "com.google.Maps", nameZH: "Google Maps", nameEN: "Google Maps",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "Google", developerEN: "Google",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "已下载的离线地图区域、街景与商家照片缓存",
            bloatReasonEN: "Downloaded Offline Maps, Street View & place photo caches",
            playbookTitleZH: "Google Maps 瘦身指引", playbookTitleEN: "Google Maps Cleanup Guide",
            playbookStepsZH: "1. 打开 Google Maps → 头像 →「Offline maps」删除不再需要的旧离线区域；\n2. 进入「Settings」→「About, terms & privacy」→「Clear application data」。",
            playbookStepsEN: "1. Open Google Maps → Avatar → Offline maps → Delete unused regions;\n2. Go to Settings → About, terms & privacy → Clear application data."
        ),
        .init(
            bundleID: "com.waze.iphone", nameZH: "Waze", nameEN: "Waze",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "Google / Waze", developerEN: "Waze",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "导航语音包与地图切片缓存", bloatReasonEN: "Navigation voice packs & map tiles",
            playbookTitleZH: "Waze 瘦身指引", playbookTitleEN: "Waze Cleanup Guide",
            playbookStepsZH: "常用地点均同步至 Waze 账号，缓存偏大时可直接卸载重装。",
            playbookStepsEN: "Saved places sync to your Waze account — safe to reinstall."
        ),
        .init(
            bundleID: "com.ubercab.UberClient", nameZH: "Uber", nameEN: "Uber",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "Uber Technologies", developerEN: "Uber",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "地图图层与叫车模块资源缓存", bloatReasonEN: "Map tiles & ride UI caches",
            playbookTitleZH: "Uber 瘦身指引", playbookTitleEN: "Uber Cleanup Guide",
            playbookStepsZH: "行程与支付方式全在云端，缓存偏大时可安全卸载重装。",
            playbookStepsEN: "Fully cloud synced — safe to reinstall anytime."
        ),
        .init(
            bundleID: "com.zimride.instant", nameZH: "Lyft", nameEN: "Lyft",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "Lyft, Inc.", developerEN: "Lyft",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "地图瓦片缓存", bloatReasonEN: "Map tile cache",
            playbookTitleZH: "Lyft 瘦身指引", playbookTitleEN: "Lyft Cleanup Guide",
            playbookStepsZH: "账户数据全在云端，可安全卸载重装释放缓存。",
            playbookStepsEN: "Cloud synced — safe to reinstall anytime."
        ),
        .init(
            bundleID: "com.airbnb.app", nameZH: "Airbnb", nameEN: "Airbnb",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "Airbnb, Inc.", developerEN: "Airbnb",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "大量房源高清实景图缓存", bloatReasonEN: "High-res listing photo caches",
            playbookTitleZH: "Airbnb 瘦身指引", playbookTitleEN: "Airbnb Cleanup Guide",
            playbookStepsZH: "订单、心愿单与房东消息全在云端，缓存较大时直接卸载重装即可清空。",
            playbookStepsEN: "Trips, wishlists & messages live in the cloud — reinstall safely to flush photo cache."
        ),
        .init(
            bundleID: "com.booking.BookingApp", nameZH: "Booking.com", nameEN: "Booking.com",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "Booking Holdings", developerEN: "Booking.com",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "酒店房型图片与行程缓存", bloatReasonEN: "Hotel gallery & trip caches",
            playbookTitleZH: "Booking.com 瘦身指引", playbookTitleEN: "Booking.com Cleanup Guide",
            playbookStepsZH: "订单均在云端保存，占用偏高时可安全重装。",
            playbookStepsEN: "Cloud synced — safe to reinstall anytime."
        ),
        .init(
            bundleID: "com.strava.stravaride", nameZH: "Strava", nameEN: "Strava",
            categoryZH: "出行与生活", categoryEN: "Travel & Lifestyle",
            developerZH: "Strava, Inc.", developerEN: "Strava",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "骑行/跑步路线地图切片与社区照片缓存",
            bloatReasonEN: "Route map tiles & activity feed photo caches",
            playbookTitleZH: "Strava 瘦身指引", playbookTitleEN: "Strava Cleanup Guide",
            playbookStepsZH: "确认最近的运动记录已同步至云端后，卸载重装即可清除地图与图片缓存。",
            playbookStepsEN: "Ensure latest workouts are synced, then reinstall to clear map & photo caches."
        ),

        // MARK: - 全球热门效率、办公与设计 (Global Productivity, Cloud & Design)
        .init(
            bundleID: "com.google.Gmail", nameZH: "Gmail", nameEN: "Gmail",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Google", developerEN: "Google",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "邮件附件预览与离线邮件缓存", bloatReasonEN: "Email attachment previews & offline mail cache",
            playbookTitleZH: "Gmail 瘦身指引", playbookTitleEN: "Gmail Cleanup Guide",
            playbookStepsZH: "所有邮件与附件均永久保存在 Google 云端；若文稿超过 1 GB，直接卸载重装立即清零本地缓存。",
            playbookStepsEN: "All mail & attachments stay safely in Google Cloud — reinstall cleanly to flush local cache."
        ),
        .init(
            bundleID: "com.microsoft.Office.Outlook", nameZH: "Microsoft Outlook", nameEN: "Microsoft Outlook",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Microsoft", developerEN: "Microsoft",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "企业邮箱本地离线副本与大附件缓存", bloatReasonEN: "Cached work emails & large attachments",
            playbookTitleZH: "Outlook 瘦身指引", playbookTitleEN: "Outlook Cleanup Guide",
            playbookStepsZH: "打开 Outlook → 头像 →「Settings」→ 点击邮箱账号 →「Reset Account」重置本地缓存（云端邮件毫发无损）。",
            playbookStepsEN: "Open Outlook → Avatar → Settings → select account → 'Reset Account' to rebuild clean cache."
        ),
        .init(
            bundleID: "us.zoom.videomeetings", nameZH: "Zoom", nameEN: "Zoom Workplace",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Zoom Video", developerEN: "Zoom",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "虚拟背景资源、会议聊天附件与客户端缓存",
            bloatReasonEN: "Virtual backgrounds, chat attachments & client cache",
            playbookTitleZH: "Zoom 瘦身指引", playbookTitleEN: "Zoom Cleanup Guide",
            playbookStepsZH: "账户与日程均在云端，缓存较大时可安全卸载重装。",
            playbookStepsEN: "Cloud synced — safe to reinstall to reclaim cache."
        ),
        .init(
            bundleID: "com.microsoft.skype.teams", nameZH: "Microsoft Teams", nameEN: "Microsoft Teams",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Microsoft", developerEN: "Microsoft",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "频道文件预览、会议媒体与图片缓存",
            bloatReasonEN: "Channel file previews, meeting media & image caches",
            playbookTitleZH: "Microsoft Teams 瘦身指引", playbookTitleEN: "Microsoft Teams Cleanup Guide",
            playbookStepsZH: "打开 Teams → 头像 →「Settings」→「Data and storage」→ 点击「Clear app data」清空缓存（所有聊天与 OneDrive 文件均在云端）。",
            playbookStepsEN: "Open Teams → Avatar → Settings → Data and storage → Clear app data."
        ),
        .init(
            bundleID: "com.getdropbox.Dropbox", nameZH: "Dropbox", nameEN: "Dropbox",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Dropbox, Inc.", developerEN: "Dropbox",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线可用文件与大文件预览缓存", bloatReasonEN: "Offline files & document preview cache",
            playbookTitleZH: "Dropbox 瘦身指引", playbookTitleEN: "Dropbox Cleanup Guide",
            playbookStepsZH: "打开 Dropbox →「Account」→「Settings」→ 点击「Clear Cache」（云端原文件安全无忧）。",
            playbookStepsEN: "Open Dropbox → Account → Settings → Clear Cache (cloud files untouched)."
        ),
        .init(
            bundleID: "md.obsidian", nameZH: "Obsidian", nameEN: "Obsidian",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Dynalist / Obsidian", developerEN: "Obsidian",
            dataSafety: .localOnly, reinstallSafe: false,
            bloatReasonZH: "本地 Markdown 知识库附件、图片与 PDF（核心个人笔记！）",
            bloatReasonEN: "Local Markdown vault attachments, images & PDFs (personal notes!)",
            playbookTitleZH: "Obsidian 安全提醒（严禁直接卸载！）", playbookTitleEN: "Obsidian Safety Notice (Do NOT Uninstall!)",
            playbookStepsZH: "Obsidian 笔记库直接存在本机或 iCloud Drive！切勿直接卸载，建议通过上方「共享文档」或 iCloud 确认全部 `.md` 笔记已备份。",
            playbookStepsEN: "Obsidian vaults live on-device or in iCloud Drive! Confirm full backup before ever uninstalling."
        ),
        .init(
            bundleID: "com.evernote.iPhone.Evernote", nameZH: "Evernote", nameEN: "Evernote",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Bending Spoons / Evernote", developerEN: "Evernote",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "离线笔记本与 PDF 附件缓存", bloatReasonEN: "Offline notebooks & PDF attachment caches",
            playbookTitleZH: "Evernote 瘦身指引", playbookTitleEN: "Evernote Cleanup Guide",
            playbookStepsZH: "打开 Evernote →「Settings」→「Notebooks」关闭不需要离线保存的笔记本（云端笔记安全保留）。",
            playbookStepsEN: "Open Evernote → Settings → Notebooks → Disable offline download for large notebooks."
        ),
        .init(
            bundleID: "com.canva.canvaeditor", nameZH: "Canva 可画", nameEN: "Canva",
            categoryZH: "摄影与创作", categoryEN: "Photo & Video Editing",
            developerZH: "Canva Pty Ltd", developerEN: "Canva",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "字体包、模板素材与高清设计图缓存", bloatReasonEN: "Font packs, templates & design export caches",
            playbookTitleZH: "Canva 瘦身指引", playbookTitleEN: "Canva Cleanup Guide",
            playbookStepsZH: "所有设计作品均自动保存在 Canva 云端，占用过大时直接卸载重装最快捷。",
            playbookStepsEN: "All designs auto-save to Canva Cloud — reinstall safely to clear local cache."
        ),
        .init(
            bundleID: "com.figma.mirror", nameZH: "Figma", nameEN: "Figma",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "Figma, Inc.", developerEN: "Figma",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "原型预览与设计稿渲染缓存", bloatReasonEN: "Prototype & canvas rendering caches",
            playbookTitleZH: "Figma 瘦身指引", playbookTitleEN: "Figma Cleanup Guide",
            playbookStepsZH: "所有设计文件全在云端，缓存较大时可安全卸载重装。",
            playbookStepsEN: "100% cloud synced — safe to reinstall anytime."
        ),
        .init(
            bundleID: "com.github.stormcolor", nameZH: "GitHub", nameEN: "GitHub",
            categoryZH: "AI 与效率", categoryEN: "AI & Productivity",
            developerZH: "GitHub / Microsoft", developerEN: "GitHub",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "代码仓库与 PR 图片缓存", bloatReasonEN: "Repo & PR media caches",
            playbookTitleZH: "GitHub 瘦身指引", playbookTitleEN: "GitHub Cleanup Guide",
            playbookStepsZH: "全部代码与通知均在云端，需要时可安全重装。",
            playbookStepsEN: "100% cloud synced — safe to reinstall anytime."
        ),
        .init(
            bundleID: "com.amazon.Lassen", nameZH: "Kindle", nameEN: "Amazon Kindle",
            categoryZH: "摄影与阅读", categoryEN: "Reading & Media",
            developerZH: "Amazon", developerEN: "Amazon",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "已下载的电子书、漫画与杂志（漫画单卷 100–500 MB）",
            bloatReasonEN: "Downloaded ebooks, manga & magazines (100–500 MB per manga volume)",
            playbookTitleZH: "Kindle 瘦身指引", playbookTitleEN: "Kindle Cleanup Guide",
            playbookStepsZH: "打开 Kindle →「Library」→ 长按已读完的图书/漫画 →「Remove Download」（已购书籍与标注永久保存在亚马逊云端）。",
            playbookStepsEN: "Open Kindle → Library → Long-press finished books/manga → 'Remove Download' (purchases & highlights stay in Amazon Cloud)."
        ),

        // MARK: - 全球热门手游 (Global Top Mobile Games)
        .init(
            bundleID: "com.roblox.robloxmobile", nameZH: "Roblox", nameEN: "Roblox",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "Roblox Corporation", developerEN: "Roblox",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "游玩过的各个 3D 体验地图模型与贴图缓存",
            bloatReasonEN: "Cached 3D experiences, meshes & textures",
            playbookTitleZH: "Roblox 瘦身指引", playbookTitleEN: "Roblox Cleanup Guide",
            playbookStepsZH: "账号、角色装扮与 Robux 全在云端，直接卸载重装即可彻底清空旧地图缓存。",
            playbookStepsEN: "Avatar, progress & Robux live in Roblox Cloud — reinstall cleanly to purge cached experience assets."
        ),
        .init(
            bundleID: "com.mojang.minecraftpe", nameZH: "Minecraft (我的世界)", nameEN: "Minecraft",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "Mojang / Microsoft", developerEN: "Mojang Studios",
            dataSafety: .localOnly, reinstallSafe: false,
            bloatReasonZH: "本地存档世界（Worlds）与材质行为包（严禁盲目卸载！）",
            bloatReasonEN: "Local saved Worlds & resource packs (Do NOT blindly uninstall!)",
            playbookTitleZH: "Minecraft 安全瘦身指引（本地存档极重要！）", playbookTitleEN: "Minecraft Safe Cleanup (Protect Local Worlds!)",
            playbookStepsZH: "1. Minecraft 存档默认保存在本机！卸载会直接删除本地世界；\n2. 优先在上方「共享文档目录」把整个 games/com.mojang 存档导出备份到 Mac，再在游戏 Settings → Storage 清理旧缓存包。",
            playbookStepsEN: "1. Local Worlds are stored ON-DEVICE — uninstalling erases them!\n2. Export your Worlds from Shared Documents above first, then remove unused packs in Settings → Storage."
        ),
        .init(
            bundleID: "com.nianticlabs.pokemongo", nameZH: "Pokémon GO", nameEN: "Pokémon GO",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "Niantic", developerEN: "Niantic",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "全世代宝可梦 3D 资源包与地图贴图",
            bloatReasonEN: "Downloaded 3D Pokémon assets & map data",
            playbookTitleZH: "Pokémon GO 瘦身指引", playbookTitleEN: "Pokémon GO Cleanup Guide",
            playbookStepsZH: "全部宝可梦与图鉴均保存在 Niantic 服务器，缓存异常膨胀时可直接卸载重装。",
            playbookStepsEN: "All Pokémon & Pokédex data live on Niantic servers — safe to reinstall."
        ),
        .init(
            bundleID: "com.supercell.magic", nameZH: "部落冲突 (Clash of Clans)", nameEN: "Clash of Clans",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "Supercell", developerEN: "Supercell",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "场景皮肤与更新包缓存", bloatReasonEN: "Scenery assets & update bundles",
            playbookTitleZH: "部落冲突瘦身指引", playbookTitleEN: "Clash of Clans Cleanup Guide",
            playbookStepsZH: "确认已绑定 Supercell ID 后，卸载重装即可释放冗余旧版本缓存。",
            playbookStepsEN: "Confirm Supercell ID is linked, then reinstall cleanly to free legacy cache."
        ),
        .init(
            bundleID: "com.supercell.scroll", nameZH: "皇室战争 (Clash Royale)", nameEN: "Clash Royale",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "Supercell", developerEN: "Supercell",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "竞技场资源与表情动画缓存", bloatReasonEN: "Arena & emote asset caches",
            playbookTitleZH: "皇室战争瘦身指引", playbookTitleEN: "Clash Royale Cleanup Guide",
            playbookStepsZH: "确认绑定 Supercell ID 后可安全卸载重装。",
            playbookStepsEN: "Confirm Supercell ID is linked — safe to reinstall."
        ),
        .init(
            bundleID: "com.supercell.laser", nameZH: "荒野乱斗 (Brawl Stars)", nameEN: "Brawl Stars",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "Supercell", developerEN: "Supercell",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "赛季皮肤与活动地图资源", bloatReasonEN: "Season skins & event map assets",
            playbookTitleZH: "荒野乱斗瘦身指引", playbookTitleEN: "Brawl Stars Cleanup Guide",
            playbookStepsZH: "确认绑定 Supercell ID 后可安全卸载重装。",
            playbookStepsEN: "Confirm Supercell ID is linked — safe to reinstall."
        ),
        .init(
            bundleID: "com.activision.callofduty.shooter", nameZH: "Call of Duty: Mobile", nameEN: "Call of Duty: Mobile",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "Activision / TiMi", developerEN: "Activision",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "海量多人/大逃杀高清地图、武器与角色皮肤包（常达 20–30 GB！）",
            bloatReasonEN: "HD maps, weapon & operator skin packs (often 20–30 GB!)",
            playbookTitleZH: "使命召唤手游瘦身指引（清资源包立省 10+ GB！）", playbookTitleEN: "COD Mobile Cleanup Guide (Save 10+ GB!)",
            playbookStepsZH: "打开游戏大厅 → 点击「Download Manager（下载管理器）」→ 右上角垃圾桶图标删除不常玩的地图与高清武器皮肤包。",
            playbookStepsEN: "Open Download Manager in lobby → tap the Trash icon to delete unused maps & HD weapon/operator packs."
        ),
        .init(
            bundleID: "com.tencent.ig", nameZH: "PUBG MOBILE (国际服)", nameEN: "PUBG MOBILE",
            categoryZH: "游戏", categoryEN: "Games",
            developerZH: "Level Infinite / Krafton", developerEN: "Level Infinite",
            dataSafety: .cloudSafe, reinstallSafe: true,
            bloatReasonZH: "多张经典地图、赛季资源包与语音包（常达 15–25 GB）",
            bloatReasonEN: "Multiple maps, season packs & voice packs (15–25 GB)",
            playbookTitleZH: "PUBG MOBILE 瘦身指引", playbookTitleEN: "PUBG MOBILE Cleanup Guide",
            playbookStepsZH: "进入游戏大厅「Download Center」→ 删除不常玩的地图与旧赛季服饰包，账号资产全在云端。",
            playbookStepsEN: "Open Download Center in lobby → Delete unused maps & old resource packs (account is cloud synced)."
        ),
    ]

    private static let byExactBundleID: [String: LocalAppKnowledge] = {
        var dict: [String: LocalAppKnowledge] = [:]
        for item in entries {
            dict[item.bundleID.lowercased()] = item
        }
        return dict
    }()

    /// Looks up rich local app knowledge by exact Bundle ID (case-insensitive) or fuzzy display name fallback.
    public static func lookup(bundleID: String, appName: String = "") -> LocalAppKnowledge? {
        let lowID = bundleID.lowercased()
        if let exact = byExactBundleID[lowID] {
            return exact
        }
        let lowName = appName.lowercased()
        if !lowName.isEmpty {
            if let byName = entries.first(where: { $0.nameZH.lowercased() == lowName || $0.nameEN.lowercased() == lowName }) {
                return byName
            }
        }
        return nil
    }
}
