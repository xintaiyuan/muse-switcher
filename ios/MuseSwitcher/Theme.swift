import SwiftUI
import UIKit

/// Shared design language for the whole app: one place for account colors,
/// quota colors, cards, avatars and quota meters so the dashboard, the
/// account switcher and the add-account sheet all look like one app.
///
/// Surfaces always come from semantic system colors (grouped backgrounds),
/// never hardcoded white/black, so dark mode works without a second palette.
/// The only fixed colors are the hero gradient and each account's own color.
enum AppTheme {
    static let cardCornerRadius: CGFloat = 20

    /// Gradient used for the dashboard summary card and the add-account header.
    static let heroGradient = LinearGradient(
        colors: [Color.indigo, Color.blue],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Quota color by how much is LEFT: comfortable, getting low, almost out.
    /// Orange instead of yellow for the middle step — yellow text and bars
    /// are hard to read on a light card.
    static func quotaColor(remainingPercent: Int) -> Color {
        if remainingPercent <= 10 { return .red }
        if remainingPercent <= 30 { return .orange }
        return .green
    }

    static func clampedPercent(_ percent: Int) -> Int {
        min(max(percent, 0), 100)
    }

    /// "5 min. ago", "2 hr. ago", "yesterday" — same style everywhere.
    static func relativeText(for date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: UserDefaults.standard.string(forKey: "appLanguage") == "id" ? "id" : "en")
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

extension QuotaSnapshot {
    /// Percent left for display, derived from percent used when the page
    /// only reported usage. Clamped so a weird page reading can never
    /// produce a bar wider than its track.
    var displayPlanRemainingPercent: Int? {
        if let remaining = planRemainingPercent {
            return AppTheme.clampedPercent(remaining)
        }
        if let used = planUsedPercent {
            return AppTheme.clampedPercent(100 - used)
        }
        return nil
    }

    var displayExtraRemainingPercent: Int? {
        if let remaining = extraRemainingPercent {
            return AppTheme.clampedPercent(remaining)
        }
        if let used = extraUsedPercent {
            return AppTheme.clampedPercent(100 - used)
        }
        return nil
    }
}

extension Color {
    /// Hex like "#3B82F6" or "3B82F6". `brightness` below 1 darkens the
    /// color, which is how the avatar gradient gets its deep end from the
    /// single color stored on the account.
    init(hex: String, brightness: Double = 1) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let red = Double((int >> 16) & 0xFF) / 255 * brightness
        let green = Double((int >> 8) & 0xFF) / 255 * brightness
        let blue = Double(int & 0xFF) / 255 * brightness
        self.init(red: red, green: green, blue: blue)
    }
}

extension View {
    /// The standard card surface: semantic grouped background, hairline
    /// border, soft shadow. Looks right in light and dark mode.
    func appCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous)
        return self
            .background(shape.fill(Color(uiColor: .secondarySystemGroupedBackground)))
            .overlay(shape.stroke(Color.primary.opacity(0.06), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 2)
    }
}

/// Round avatar with the account's initial over a gradient of its color,
/// plus a small status dot (green = session cookies saved, gray = none).
struct AccountAvatar: View {
    let account: MuseAccount
    var size: CGFloat = 52
    var showsStatus: Bool = true

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: account.colorHex),
                            Color(hex: account.colorHex, brightness: 0.68)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Text(initial)
                .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .overlay(alignment: .bottomTrailing) {
            if showsStatus {
                Circle()
                    .fill(account.isLoggedIn ? Color.green : Color(uiColor: .systemGray3))
                    .frame(width: max(size * 0.28, 9), height: max(size * 0.28, 9))
                    .overlay(
                        Circle().stroke(Color(uiColor: .secondarySystemGroupedBackground), lineWidth: 2)
                    )
            }
        }
        .accessibilityHidden(true)
    }

    private var initial: String {
        let trimmed = account.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased()
    }
}

/// A quota bar that fills with what is LEFT, colored by how much remains.
struct QuotaBar: View {
    let remainingPercent: Int
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(AppTheme.quotaColor(remainingPercent: remainingPercent))
                    .frame(width: geometry.size.width * fraction)
            }
        }
        .frame(height: height)
        .animation(.easeInOut(duration: 0.35), value: remainingPercent)
        .accessibilityHidden(true)
    }

    private var fraction: CGFloat {
        CGFloat(AppTheme.clampedPercent(remainingPercent)) / 100
    }
}

/// One quota line, readable at a glance: label and "% left" on top, the bar
/// under it, then the page's own value and reset/subtext as a caption.
///
/// When the page gave no percentage at all, the bar is dropped and the raw
/// value takes the "% left" spot instead of inventing a number.
struct QuotaMeter: View {
    @AppStorage("appLanguage") private var appLanguage = "en"
    let label: String
    let value: String
    let subtext: String?
    let remainingPercent: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L(label))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                if let remaining = remainingPercent {
                    Text(String(format: L("%@%% left"), "\(remaining)"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AppTheme.quotaColor(remainingPercent: remaining))
                        .monospacedDigit()
                } else if !value.isEmpty {
                    Text(value)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.trailing)
                }
            }
            if let remaining = remainingPercent {
                QuotaBar(remainingPercent: remaining)
            }
            if let detail = detailText {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// The page's own words under the bar: its value (unless that value is
    /// already shown in place of a missing percentage) and its subtext,
    /// e.g. a reset time.
    private var detailText: String? {
        var parts: [String] = []
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if remainingPercent != nil, !trimmedValue.isEmpty {
            parts.append(trimmedValue)
        }
        if let subtext = subtext {
            let trimmedSubtext = subtext.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedSubtext.isEmpty {
                parts.append(trimmedSubtext)
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Compact quota readout for list rows (the account switcher): percent left
/// over a short bar, or a quiet placeholder when nothing was checked yet.
struct QuotaMiniReadout: View {
    @AppStorage("appLanguage") private var appLanguage = "en"
    let snapshot: QuotaSnapshot?

    var body: some View {
        if let snapshot = snapshot {
            if let remaining = snapshot.displayPlanRemainingPercent {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(String(format: L("%@%% left"), "\(remaining)"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.quotaColor(remainingPercent: remaining))
                        .monospacedDigit()
                    QuotaBar(remainingPercent: remaining, height: 5)
                        .frame(width: 64)
                }
            } else {
                Text(snapshot.planValue)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
        } else {
            Text(L("No quota yet"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Language (English / Bahasa Indonesia)

/// App language, stored in UserDefaults under "appLanguage"
/// ("en" default, or "id"). Views read it through
/// `@AppStorage("appLanguage")` so changing it re-renders them
/// right away; `L(_:)` below reads the same key for the lookup.
/// Only this app's own UI text goes through `L(_:)` — approval /
/// quota matching against muse.ai page text is untouched.
enum AppLanguage: String, CaseIterable {
    case en
    case id

    var displayName: String {
        switch self {
        case .en: return "English"
        case .id: return "中文"
        }
    }
}

/// Localizes one hardcoded English UI string. English (and any
/// string missing from the Indonesian dictionary) falls back to
/// the string itself, so untranslated text still shows in English
/// instead of breaking. Format strings keep their `%@`
/// placeholders in both languages and are filled by the caller
/// with `String(format:)`.
func L(_ en: String) -> String {
    return AppLocalization.indonesian[en] ?? en
}

enum AppLocalization {
    static let indonesian: [String: String] = [
        "Cancel": "取消",
        "Done": "好",
        "Save": "存",
        "Edit": "改",
        "Close": "关",
        "Open": "开",
        "Later": "后",
        "Update": "更新",
        "Share": "享",
        "Dismiss": "忽略",
        "Create": "创建",
        "Select": "选择",
        "Rename": "改名",
        "Remove": "移除",
        "Copy": "抄",
        "Copied": "已抄",
        "Retry": "再",
        "Stop": "停",
        "Name": "名",
        "Account": "账号",
        "Accounts": "账号",
        "Dashboard": "主页",
        "Language": "语言",
        "Type": "类",
        "Enabled": "启用",
        "Description": "说明",
        "Instructions": "说明",
        "Members": "成员",
        "Archive": "归档",
        "Running": "运行",
        "Selected": "已选",
        "Status": "状态",
        "Proxy": "代",
        "Not selected": "未选中",
        "Member": "成员",
        "Full": "全",
        "Filtered": "过滤",
        "Additional tokens": "额外额度",
        "No quota yet": "暂无额度",
        "Quota not checked yet": "尚未查额度",
        "Quota": "额",
        "Logged in": "已登录",
        "Not logged in": "未登录",
        "Sign in": "登录",
        "Current account": "当前账号",
        "Opening account…": "打开账号…",
        "This account no longer exists.": "此账号已不存在。",
        "Back to dashboard": "回主页",
        "All accounts and quota": "全部账号与额度",
        "Switch account": "切换账号",
        "Reload": "重载",
        "Reload page": "重载页",
        "Refresh quota": "刷新额度",
        "More actions": "更多操作",
        "☀️ Keep-awake on — screen stays on for auto-approve": "☀️ 常亮开 — 屏幕为自动批准保持亮",
        "Keep-awake on, screen stays on for auto-approve": "常亮开，屏幕为自动批准保持亮",
        "Add account": "加账号",
        "Import backup": "导入备份",
        "Delete account?": "删除账号？",
        "The account, its saved session cookies and its quota are removed from this iPhone. This cannot be undone.": "该账号、保存的会话 Cookie 和额度从本机删除，无法撤销。",
        "Filtered — danger cards stay manual": "过滤 — 危险卡片手动处理",
        "Full — allow everything": "全开 — 全部允许",
        "Filtered: one-time tool “Allow” buttons for this account are clicked automatically, including publish/post/upload/schedule content. Payment/purchase, sending email or messages to people, cards whose main purpose is deleting, password/credential/security changes, “Always allow”, and anything ambiguous stay manual.\n\nFull: EVERY standard one-time “Allow”/“Approve” card is clicked automatically, whatever the task — including payment, deleting and password cards. Only “Always allow” (permanent permission) is never clicked. Full is dangerous: only choose it for an account where that is really what you want. Detection is text-based and cannot be perfect in either mode.": "Tersaring: tombol “Allow” sekali pakai untuk akun ini diklik otomatis, termasuk publish/post/upload/jadwalkan konten. Pembayaran/pembelian, kirim email atau pesan ke orang, kartu yang tujuan utamanya menghapus, perubahan password/kredensial/keamanan, “Always allow”, dan apa pun yang ambigu tetap manual.\n\nPenuh: SEMUA kartu “Allow”/“Approve” sekali pakai standar diklik otomatis, apa pun tugasnya — termasuk pembayaran, hapus, dan password. Hanya “Always allow” (izin permanen) yang tidak pernah diklik. Mode Penuh berbahaya: pilih hanya untuk akun yang memang kamu mau begitu. Deteksinya berbasis teks dan tidak bisa sempurna di mode mana pun.",
        "Hides this update until a newer version is released": "隐藏此更新，直到有更新版本",
        "Most quota left": "额度剩最多",
        "Open an account and its quota will show up here.": "打开一个账号，额度会显示在这里。",
        "Refresh quota for open accounts": "刷新已打开账号额度",
        "Group Chats": "群聊",
        "Your groups, with @mentions, roles, review and A2A relay.": "你的群，带 @提及、角色、评审、A2A接力。",
        "Open your group chats": "打开你的群聊",
        "Manage": "管理",
        "Manage accounts: reorder, rename or delete": "管理账号：排序、改名或删除",
        "Search accounts by name or email": "按名字或邮箱搜索账号",
        "Clear search": "清除搜索",
        "Open account": "打开账号",
        "Dedicated proxy…": "专用代理…",
        "Reorder accounts": "账号排序",
        "Change auto-approve mode…": "更改自动批准模式…",
        "Turn on auto-approve…": "开启自动批准…",
        "Delete account": "删除账号",
        "Open to check quota": "打开查额度",
        "Opens this account": "打开此账号",
        "Dedicated proxy": "专用代理",
        "Proxy off": "代理关",
        "Proxy configured but off": "代理已配但关",
        "No accounts yet": "暂无账号",
        "Add your first Muse account and switch between accounts without logging in again. Each one keeps its own isolated session, with the real desktop muse.ai.": "添加你的第一个 Muse 账号，之后切换账号不用再登录。每个账号有独立会话，用的是真正的桌面版 muse.ai。",
        "Import a backup instead": "改为导入备份",
        "Auto-approve": "自动批准",
        "Off by default, per account (long-press an account card): Filtered clicks one-time “Allow” buttons but keeps payment, sending email/messages to people, delete-purpose, password/security and “Always allow” cards manual — publish/post/upload/schedule content is allowed. Full clicks every standard one-time “Allow”/“Approve” card whatever the task, payment/delete/password included; only “Always allow” is never clicked. While the app is in front, up to 4 auto-approve accounts are watched in hidden pages (rotating every 60 seconds when more are on), so you do not need to open each chat. The setting is local to this iPhone and is not included in cookie backups.": "默认关，按账号（长按账号卡）：过滤点击一次性“Allow”按钮，但付款、给人发邮件/消息、删除类、密码/安全和“Always allow”卡片手动——发布/发帖/上传/定时内容允许。全开点击每个标准一次性“Allow”/“Approve”卡片，不管任务，付款/删除/密码都包括；只有“Always allow”永不点击。应用在前台时，最多 4 个自动批准账号在隐藏页被盯着（更多开启时每 60 秒轮换），不用逐个打开聊天。此设置只在本机，不含在 Cookie 备份中。",
        "Keep screen awake for auto-approve": "自动批准时保持屏幕亮",
        "iOS cannot run auto-approve in the background. With this on, the screen will not dim or lock while Muse Switcher is in front, so approvals keep being clicked while you are away. You can leave the app on the dashboard — auto-approve accounts are watched in hidden pages. Uses more battery.": "iOS 不能后台运行自动批准。开此后，Muse Switcher 在前台时屏幕不暗不锁，你不在时批准继续点击。可停在主页——自动批准账号在隐藏页被盯着。更耗电。",
        "No account has auto-approve on yet — long-press an account card to turn it on.": "还没有账号开自动批准——长按账号卡开启。",
        "No auto-approvals logged yet.": "暂无自动批准记录。",
        "Updates": "更新",
        "Check for updates": "检查更新",
        "Checking for updates…": "正在检查更新…",
        "Checks GitHub for a newer Muse Switcher release now": "立即去 GitHub 查更新的 Muse Switcher 版本",
        "Backup": "备份",
        "Export all cookies": "导出全部Cookie",
        "Plain cookies backup (JSON)": "明文Cookie备份(JSON)",
        "Same format as the Mac app": "与 Mac 应用同格式",
        "The backup file is unprotected — treat it like a password. It uses the same format as the Mac app, so you can move accounts between devices. Proxy settings and passwords are not included.": "备份文件无保护——当密码对待。与 Mac 应用同格式，可在设备间移账号。不含代理设置和密码。",
        "Could not write the backup file.": "无法写入备份文件。",
        "Could not access the selected file.": "无法访问所选文件。",
        "Could not read the selected file.": "无法读取所选文件。",
        "This file does not look like a Muse Switcher backup.": "此文件不像 Muse Switcher 备份。",
        "Couldn't check for updates. Check your connection and try again.": "检查更新失败。检查网络再试。",
        "Choose the language for this app. It applies right away and is saved on this iPhone.": "选本应用语言。立即生效，并保存在本机。",
        "Select accounts": "选择账号",
        "Manage accounts": "管理账号",
        "Select All": "全选",
        "Deselect All": "取消全选",
        "Stops reordering": "停止排序",
        "Shows drag handles to reorder accounts": "显示拖动手柄给账号排序",
        "Select several accounts to delete at once": "选多个账号一次删除",
        "Tap accounts to select them, then Delete. Select All picks every account in this list.": "点账号选中，再删除。全选选此列表每个账号。",
        "Tap Edit, then drag the handles to change the order accounts appear in on the dashboard and in the switcher. Tap Select to delete several accounts at once.": "点编辑，拖手柄改变账号在主页和切换器中的顺序。点选择一次删除多个账号。",
        "No accounts": "无账号",
        "There are no accounts on this iPhone. Tap Done and add one from the dashboard.": "本机无账号。点完成，从主页添加。",
        "Tap to deselect": "点取消选择",
        "Tap to select for deletion": "点选择删除",
        "None selected": "未选中",
        "Delete, nothing selected": "删除，未选中",
        "Delete 1 account?": "删除1账号?",
        "Delete 1 account": "删除1账号",
        "Account name": "账号名",
        "Rename account": "账号改名",
        "Only the name shown in this app changes. The Muse account itself is untouched.": "只改本应用显示的名字。Muse 账号本身不受影响。",
        "Use a dedicated proxy for this account": "给此账号用专用代理",
        "Only this account's traffic uses it — sign-in, chats, quota and group chats included. Other accounts keep their own connection. If the proxy is down, this account will not load instead of silently using your real IP.": "只有该账号流量用它——登录、聊天、额度和群聊都包括。其他账号用各自连接。代理挂了，该账号不加载，而不是悄悄用你的真实 IP。",
        "Host (gate.example.com)": "主机 gate.example.com",
        "Port (8080)": "端口8080",
        "Username (optional)": "用户名(可选)",
        "Password (saved — leave blank to keep)": "密码（已保存—留空保留）",
        "Password (optional)": "密码（可选）",
        "Leave username and password empty if your provider whitelists your IP instead. The password is stored in this iPhone's Keychain only — never in the cookie backup.": "若服务商用 IP 白名单，用户名密码留空。密码只存本机钥匙串——绝不进 Cookie 备份。",
        "Fill the fields from this": "用它填充字段",
        "How do I get a proxy?": "如何获取代理？",
        "Paste what your provider gave you": "粘贴服务商给你的内容",
        "Also accepts host:port:user:pass. Filling only puts the values in the fields above — check them, test, then Save.": "也接受 host:port:user:pass。填充只是把值填进上方字段——检查、测试，再保存。",
        "Testing…": "测试…",
        "Test connection": "测试连接",
        "Saving reloads this account's page next time you open it, so the new route applies to everything. The login itself is kept.": "保存后下次打开该账号页面重载，新路线用于一切。登录保留。",
        "Remove proxy from this account": "移除此账号代理",
        "Remove this account's proxy?": "移除此账号代理？",
        "Remove proxy": "移除代理",
        "The saved password is deleted too, and the account goes back to your normal connection.": "已保存密码也删除，账号恢复正常连接。",
        "Enter the proxy host — the address your provider gave you, like gate.example.com or 203.0.113.10.": "输入代理主机——服务商给你的地址，如 gate.example.com 或 203.0.113.10。",
        "The port must be a number between 1 and 65535, like 8080 or 1080.": "端口须为 1 到 65535 的数字，如 8080 或 1080。",
        "The username cannot contain spaces. Copy it exactly as your provider gave it.": "用户名不能含空格。原样复制服务商给的。",
        "You typed a password but no username. Fill in both, or clear both if your provider whitelists your IP.": "你输了密码没输用户名。都填，或服务商白名单 IP 则都清空。",
        "You typed a username but no password. Fill in both, or clear both if your provider whitelists your IP.": "你输了用户名没输密码。都填，或服务商白名单 IP 则都清空。",
        "The password could not be saved to the Keychain, so nothing was changed. Unlock the iPhone and try again.": "密码无法存入钥匙串，未做更改。解锁 iPhone 再试。",
        "The proxy could not be removed. Try again.": "无法移除代理。再试。",
        "That does not look like a proxy address. Use protocol://user:pass@host:port (protocol is http or socks5) or host:port:user:pass — the tutorial shows examples.": "那不像代理地址。用 protocol://user:pass@host:port（protocol 为 http 或 socks5）或 host:port:user:pass——教程有例子。",
        "Filled in. Test the connection, then Save.": "已填充。测试连接，再保存。",
        "Method": "方式",
        "Login in app": "应用登录",
        "Import cookies": "导入 Cookie",
        "How to add this account": "如何添加此账号",
        "Email (optional)": "邮箱(可选)",
        "The name is only a label in this app, so make it easy to tell apart — for example the account's purpose.": "名字只是本应用标签，起得好区分——如账号用途。",
        "Could not add account": "无法添加账号",
        "Add a Muse account": "添加 Muse 账号",
        "Its own isolated session, switchable any time without logging in again.": "独立会话，随时切换不用再登录。",
        "After creating the account, muse.ai opens in its own isolated view. Sign in once — your session is saved automatically.": "创建账号后，muse.ai 会在独立视图打开。登录一次——会话自动保存。",
        "Create account": "创建账号",
        "How do I get my cookies?": "如何获取 Cookie？",
        "Step by step, in plain words — from Muse Switcher on your Mac or from your browser. Ada ringkasan Bahasa Indonesia juga.": "分步大白话——从 Mac 上 Muse Switcher 或浏览器。也有印尼语摘要。",
        "Opens a step-by-step cookie tutorial": "打开分步 Cookie 教程",
        "Pasted cookies": "粘贴Cookie",
        "Paste cookies": "粘贴 Cookie",
        "Accepts a JSON array, Netscape cookies.txt, or a raw name=value; header. Get them from the Cookie Editor browser extension on your Mac.": "接受 JSON 数组、Netscape cookies.txt 或原始 name=value; 头。从 Mac 上的 Cookie Editor 扩展获取。",
        "Choose a file…": "选择文件…",
        "A full Muse Switcher backup file works here too — every account in it is added, duplicates skipped.": "完整的 Muse Switcher 备份文件也可以——其中账号全部添加，重复的跳过。",
        "Dedicated proxy address, optional": "专用代理地址，可选",
        "Dedicated proxy (optional)": "专用代理（可选）",
        "Leave empty for your normal connection. Accepts http:// or socks5:// with user:pass@host:port, or host:port:user:pass. It applies to the account created here; a multi-account backup file keeps each account proxy-free, set them afterwards from the account card. Never use a free proxy for a logged-in account.": "留空用你的正常连接。接受带 user:pass@host:port 的 http:// 或 socks5://，或 host:port:user:pass。它用于此处创建的账号；多账号备份文件里各账号不带代理，之后在账号卡设置。已登录账号绝不要用免费代理。",
        "That proxy address does not look right. Use protocol://user:pass@host:port (protocol is http or socks5) or host:port:user:pass — or clear the field to use your normal connection.": "那代理地址不对。用 protocol://user:pass@host:port（protocol 为 http 或 socks5）或 host:port:user:pass——或清空字段用正常连接。",
        "No cookies found. Paste a JSON array, Netscape cookies.txt, or a raw Cookie header.": "未找到 Cookie。粘贴 JSON 数组、cookies.txt 或原始 Cookie 头。",
        "No cookies found in this file.": "此文件未找到 Cookie。",
        "This group is gone": "此群已消失",
        "It was deleted, so there is no thread to show.": "已被删除，无对话可看。",
        "Delete this group?": "删除这个群？",
        "Start a new topic?": "开始新话题？",
        "Keep shared context": "保留共享背景",
        "Clear shared context too": "同时清除共享背景",
        "The group and its whole message history, shared context and skills are removed from this iPhone. The accounts themselves are untouched. This cannot be undone.": "该群及其全部消息历史、共享背景和技能从本机删除。账号本身不受影响，无法撤销。",
        "Kept from the old one-prompt group chats. Read-only — open one to reread it, or delete it from its menu.": "旧版单提示群聊留下的。只读——打开重读，或从菜单删除。",
        "New group": "新建群",
        "A round is running — keep this screen open. You can read any group meanwhile, but sending waits until it finishes.": "一轮正在运行——保持此页打开。可以看任何群，但发送要等它结束。",
        "Several accounts, one room": "多账号，一房间",
        "A group keeps its members, its history and what they share: background context, a role for each member, and skills. Ask everyone at once, let one draft and the others review, or let members hand off to each other — the same collaboration modes as the Mac app.": "群会保留成员、历史和共享内容：背景、每人角色和技能。可同时问所有人、一人起草其他人评审，或成员间互相交接——与 Mac 版相同的协作模式。",
        "Add an account first": "先添加账号",
        "A group is made of your Muse accounts, and there are none on this iPhone yet. Add one or two on the dashboard, then come back.": "群由你的 Muse 账号组成，本机还没有。先在主页加一两个，再回来。",
        "Create your first group": "创建第一个群",
        "Prompts go into each account's chat that is already open, like the Mac app — a group does not start new muse.ai chats. An account sitting on Spaces or settings is taken to muse.ai home first.": "提示发进每个已打开的账号聊天，如 Mac 应用——群不新建 muse.ai 聊天。停在 Spaces 或设置的账号先带到 muse.ai 首页。",
        "An account with an unsent draft in its chat box is skipped, never overwritten.": "聊天框里有未发送草稿的账号会被跳过，绝不覆盖。",
        "No member limit, but accounts run in waves so the phone is never holding every desktop page at once — big groups simply take longer. Keep this screen open while a round runs; iOS can still reclaim a page under memory pressure, and that member will say so instead of hanging.": "成员数不限，但账号分波运行，手机不会同时抱着每个桌面页——大群只是更久。一轮运行时保持此页打开；iOS 内存紧张仍可能回收页面，该成员会说明而不是卡死。",
        "Every account spends its own quota, and review chains and handoffs spend it more than once.": "每个账号花自己的额度，评审链和交接会花不止一次。",
        "Archive · read-only": "归档 · 只读",
        "Readable now; sending waits for the running round.": "可读；发送等当前轮结束。",
        "No members left — edit to add accounts": "已无成员——编辑添加账号",
        "Delete group…": "删除群…",
        "Edit group": "编辑群",
        "Knowledge & skills": "知识与技能",
        "New topic…": "新话题…",
        "e.g. Code review board": "如 代码评审组",
        "Pick at least one": "至少选一个",
        "No upper limit — but every member is a full desktop muse.ai, run in waves, so a big group takes a while and every account spends its own quota. Two to five is the sweet spot on a phone.": "无上限——但每位成员都是完整桌面版 muse.ai，分波运行，大群要一会儿且每账号花自己的额度。手机上二到五人最合适。",
        "Not logged in yet — it will be skipped until it is": "尚未登录——登录前会被跳过",
        "Speaking order": "发言顺序",
        "drafts": "草稿",
        "finalises": "定稿",
        "reviews": "评审",
        "Review flow is defined by this order: the first member drafts, the middle members cross-review, the last one finalises.": "评审流程由此顺序定：首位起草、中间交叉评审、末位定稿。",
        "Answers are shown in this order, and it is the order waves start in.": "回答按此顺序显示，波次也按此顺序开始。",
        "Collaboration mode": "协作模式",
        "Handoff limit": "交接上限",
        "How many times a reply may hand off to another member before the round stops on its own. Each hop is another full answer, on that account's quota.": "一轮自动停止前，回复可交接给另一成员的次数。每一跳都是一次完整回答，花该账号额度。",
        "Pick at least two members for a real draft-and-review chain.": "至少选两名成员，才有真正的起草评审链。",
        "A handoff needs someone to hand off to — pick at least two members.": "交接需要有人可交——至少选两名成员。",
        "All target members answer at the same time — best for comparing takes.": "所有目标成员同时回答——适合对比不同看法。",
        "First member drafts → middle members cross-review → last member finalises.": "首位成员起草 → 中间成员交叉评审 → 末位成员定稿。",
        "Members can @mention another member in a reply to hand off automatically.": "成员可在回复中 @提及 另一成员自动交接。",
        "Shared context, a role per member, group skills. Uses the saved members — save member changes first if you just made some.": "共享背景、每人角色、群技能。用已保存成员——刚改过成员先保存。",
        "Delete group": "删除群",
        "Folded into the next prompt each member receives after you save — once per account, inside its own open chat, so that first reply carries a little extra quota.": "保存后并入每位成员收到的下一条提示——每账号一次，在其打开的聊天内，所以首条回复多花一点额度。",
        "Shared context": "共享背景",
        "Project background, goals, constraints, or conclusions from past discussions…": "项目背景、目标、约束或以往讨论结论…",
        "Member roles": "成员角色",
        "No members left in the app — edit the group to add accounts before giving anyone a role.": "应用中已无成员——编辑群添加账号，再给人分配角色。",
        "Free text, told to that member and listed for the others — “you are the security auditor” genuinely changes the answers. Leave blank for no role.": "自由文本，告诉该成员并列给其他人——“你是安全审计员”确实会改变回答。留空则无角色。",
        "Group skills": "群技能",
        "The Mac app imports these from a global skill library; this app has no library, so a skill here is written or pasted per group. Enabled skills are briefed to every member with the shared context.": "Mac 应用从全局技能库导入；本应用无库，技能在此按群编写或粘贴。已启用技能随共享背景简报给每位成员。",
        "Add a skill": "加技能",
        "Off — kept here, not briefed": "关 — 留在此，不简报",
        "e.g. Senior architect / Security auditor / Product manager": "如 高级架构师 / 安全审计员 / 产品经理",
        "Skill name": "技能名",
        "e.g. Code security review": "如 代码安全评审",
        "One line: when should members use this?": "一行：成员何时用它？",
        "The skill itself — rules, checklists, house style. Pasting a SKILL.md body from the Mac app works.": "技能本身——规则、清单、风格。粘贴 Mac 应用的 SKILL.md 正文可用。",
        "Off keeps the skill in the group without briefing it to anyone.": "关则技能留在群里，不简报给任何人。",
        "New skill": "新技能",
        "Edit skill": "改技能",
        "Parallel": "并行",
        "Review": "评审",
        "A2A relay": "A2A接力",
        "Queued": "排队",
        "Preparing": "准备中",
        "Sending": "发送",
        "Waiting for reply": "等待回复",
        "Failed": "失败",
        "Needs sign-in": "需登录",
        "Timed out": "超时",
        "Cancelled": "已取消",
        "Group no longer exists": "群已不存在",
        "It may have been deleted. Go back to see your other group chats.": "可能已被删除。返回看其他群聊。",
        "Save this round": "保存本轮",
        "How group chats work": "群聊如何工作",
        "More": "多",
        "All target members respond in parallel.": "所有目标成员并行回答。",
        "First member drafts → middle members cross-review → last member finalizes.": "首位成员起草 → 中间成员交叉评审 → 末位成员定稿。",
        "Members can @ another member in a reply to hand off automatically. Target one member to start a relay — @all leaves nobody to hand off to.": "成员可在回复中 @ 另一成员自动交接。指定一名成员开始接力——@all 没人可交。",
        "Jump to latest message": "跳到最新消息",
        "Nothing was kept from this chat": "此聊天未保留任何内容",
        "Ask a question below": "在下方提问",
        "This archived entry has no messages.": "此归档条目无消息。",
        "Type @ to mention a specific member, use @Muse auto-select to route by remaining quota, or send to all members — no mention means everyone answers.": "输入 @ 提及特定成员，用 @Muse 自动选按剩余额度路由，或发给全体——无提及表示所有人回答。",
        "Archived group chat — read-only. It is kept for the answers, not for sending; start a new group to ask these accounts again.": "已归档群聊——只读。保留是为了看回答，不能发送；新建群再问这些账号。",
        "Another group chat is running. Draft here if you like — sending unlocks when that round finishes.": "另一个群聊正在运行。可先在此起草——那轮结束后发送解锁。",
        "None of this group's accounts still exist, so there is nobody to send to. Edit the group to add accounts back.": "该群账号都不存在了，没人可发。编辑群把账号加回。",
        "@All members": "@全体",
        "@Muse auto-select": "@Muse 自动选",
        "Everyone in the group": "群里所有人",
        "Auto-select by remaining quota": "按剩余额度自动选",
        "Message the group… @member, @all, or @Muse": "给群发消息… @成员、@all 或 @Muse",
        "Send to group": "发送到群",
        "Not sent": "未发",
        "Could not retry": "无法重试",
        "Saved to shared context": "已存入共享背景",
        "account deleted": "账号已删除",
        "No reply came back.": "无回复。",
        "Save context": "保存背景",
        "Continue in account": "在账号中继续",
        "Auto-selected": "已自动选",
        "Where your message goes": "你的消息去哪",
        "Who answers": "谁回答",
        "Modes and context": "模式与背景",
        "Into each account's chat that is already open — it does not start a new chat. An account sitting on a page without a chat box, like Spaces or settings, is taken to muse.ai home first.": "发进每个已打开的账号聊天——不新建聊天。停在无聊天框页面（如 Spaces 或设置）的账号，会先带到 muse.ai 首页。",
        "An account with an unsent draft in its chat box is skipped, never overwritten. Its card says so, and Retry works once you have sent or cleared that draft.": "聊天框里有未发送草稿的账号会被跳过，绝不覆盖。其卡片会说明，发送或清除草稿后重试即可。",
        "Keep this screen open while a round runs. The accounts' pages stay alive behind it; leaving can strand answers halfway.": "一轮运行时保持此页打开。账号页面在后台活着；离开可能让回答半途而废。",
        "Every account that answers spends its own quota.": "每个回答的账号花自己的额度。",
        "No mention and no chips selected means all members. Chips above the composer pick targets without touching your text; mentions in the text work too — type @ and choose, names with spaces included.": "无提及且未选标签表示全体成员。输入框上方标签选目标不碰你的文本；文本中提及也可——输入 @ 选择，带空格的名字也行。",
        "@Muse auto-select routes to the member with the most quota left, instead of asking everyone.": "@Muse 自动选会把问题交给剩余额度最多的成员，而不是问所有人。",
        "A2A handoff needs someone left to hand off to: @all will not relay, because everyone is already in. Target one member to start a relay, and they can @ the next member themselves.": "A2A 交接需要还有人可交：@all 不会接力，因为大家都已加入。先指定一名成员开始接力，他们可再 @ 下一位。",
        "Parallel: all target members answer the same question. Review flow: the first member drafts, the middle members cross-review, the last one finalizes — member order is the pipeline.": "并行：所有目标成员回答同一问题。评审流程：首位起草、中间交叉评审、末位定稿——成员顺序即流水线。",
        "Save context keeps the start of a reply in the group's shared context, and Save this round keeps a summary of the latest answers. Members are given that context with later messages; the oldest entries fall off once it grows past 8,000 characters.": "保存背景把回复开头存入群共享背景，保存本轮存最新回答摘要。之后消息会给成员该背景；超过 8,000 字最旧的掉出。",
        "How to get cookies": "如何取 Cookie",
        "What are cookies?": "何为Cookie?",
        "A small piece of text that proves you are already logged in. Copy it from your computer, paste it here, and this app opens the account — no password typing. Pick the one way below that fits you.": "一小段证明你已登录的文本。从电脑复制、粘到这里，应用就能打开账号——不用输密码。选下面适合你的方式。",
        "Cookies are your login": "Cookie 即登录",
        "Anyone who has them can open your account without your password. Never send them to anyone, and never paste them into a website, a chat, or an AI — only move them between your own devices.": "拿到它们的人不用密码就能打开你的账号。绝不要发给任何人，也不要粘进网站、聊天或 AI——只在你自己的设备间转移。",
        "Easiest: one account from Muse Switcher on your Mac": "最简单：Mac 上 Muse Switcher 取一账号",
        "Open Muse Switcher on your Mac. Click the account you want, so it opens and its card expands. Check that it is logged in — you can see its chats.": "在 Mac 打开 Muse Switcher。点你要的账号，它打开且卡片展开。确认已登录——能看到聊天。",
        "On that account's card, click the small cookie icon in the bottom row. When you hover over it, it says “Copy Cookie (Netscape)”. A message like “Copied 12 cookies (NETSCAPE)” appears. The cookies are now copied — you will not see them yet.": "在该账号卡上，点底行小 Cookie 图标。悬停显示“Copy Cookie (Netscape)”。会出现“Copied 12 cookies (NETSCAPE)”之类消息。Cookie 已复制——你还看不到。",
        "Get the copy to your iPhone. If your Mac and iPhone use the same Apple ID and are near each other, the copy usually appears on the iPhone by itself (Universal Clipboard) — just paste in the next step. If not, paste it into a note or text file on the Mac, AirDrop that file to your own iPhone, open it, and copy everything.": "把副本弄到 iPhone。若 Mac 与 iPhone 同一 Apple ID 且靠近，副本通常自动出现在 iPhone（通用剪贴板）——下一步直接粘贴。否则粘进 Mac 上的备忘录或文本文件，隔空投送到你的 iPhone，打开并全选复制。",
        "Back here: type a name for the account, tap the “Paste cookies” box, and paste. Long lines of gibberish are normal. Do not edit or shorten them.": "回到这里：给账号起名，点“粘贴 Cookie”框并粘贴。长串乱码很正常。不要改或缩短。",
        "Tap “Import cookies”. The account is added and opened.": "点“导入 Cookie”。账号添加并打开。",
        "The cookie icon only shows on the account that is currently open, so always click the right account first.": "Cookie 图标只在当前打开的账号上显示，所以先点对账号。",
        "All accounts at once: a backup file": "一次全部账号：备份文件",
        "In Muse Switcher on your Mac, click the cloud icon at the top. When you hover over it, it says “Encrypted backup & WebDAV sync”.": "在 Mac 的 Muse Switcher 里点顶部云图标。悬停时显示“Encrypted backup & WebDAV sync”。",
        "Find the card called “Plain cookies backup (JSON)” and click “Export all cookies”. Save the file. Its name looks like muse-switcher-cookies-2026-12-11.json.": "找到“Plain cookies backup (JSON)”卡片，点“Export all cookies”。保存文件。文件名像 muse-switcher-cookies-2026-12-11.json。",
        "AirDrop that file to your own iPhone, so it ends up in the Files app.": "把文件隔空投送到 iPhone，进「文件」应用。",
        "Back here, tap “Choose a file…” and pick it. Every account in the file is added, and accounts you already have are skipped.": "回到这里，点“选择文件…”并选中它。文件内账号全部添加，已有的跳过。",
        "Do not paste a backup file into the text box — always use “Choose a file…”. And the encrypted .musebackup file from that same page does not work in this app; you need the plain JSON one, so treat the file like a password and delete it when you are done.": "不要把备份文件粘进文本框——始终用“选择文件…”。同页的加密 .musebackup 文件在本应用不能用；要用明文 JSON，把它当密码，用完删除。",
        "No desktop app? Copy from your browser": "无桌面应用？从浏览器复制",
        "On your computer, open muse.ai in your browser and log in. Check that your chats load. Make sure it is the account you want.": "在电脑浏览器打开 muse.ai 并登录。确认聊天能加载。确保是你要的账号。",
        "Install a cookie exporter extension, for example Cookie Editor. Only get it from your browser's official extension store.": "安装 Cookie 导出扩展，如 Cookie Editor。只从浏览器官方扩展商店获取。",
        "Keep the muse.ai tab open and in front, then open the extension. Export or copy ALL cookies for this site, as JSON. Button names differ per extension — look for words like “Export” or “Copy”, and choose JSON.": "保持 muse.ai 标签打开在前，再打开扩展。导出或复制本站全部 Cookie，用 JSON。各扩展按钮名不同——找“Export”或“Copy”，选 JSON。",
        "Move the text or file to your own iPhone the same way as above: your own clipboard, or AirDrop. Then paste it into the “Paste cookies” box here — or, if it is a .json file, use “Choose a file…”.": "用同样方式把文本或文件移到你的 iPhone：自己的剪贴板，或隔空投送。然后粘进这里的“粘贴 Cookie”框——若是 .json 文件，用“选择文件…”。",
        "Type a name and tap “Import cookies”.": "输入名字，点“导入 Cookie”。",
        "Export while you are on muse.ai, not on another site. One browser profile holds one Muse account, so repeat this per account.": "在 muse.ai 上导出，别在其他网站。一个浏览器配置只有一个 Muse 账号，每个账号重复一次。",
        "What this app accepts": "本应用接受什么",
        "In the paste box:": "粘贴框中：",
        "A JSON array — text that starts with [ — like a browser extension export.": "JSON 数组——以 [ 开头，类似浏览器扩展导出。",
        "Netscape cookies.txt — lines separated by tabs. This is what the Mac app's cookie icon copies.": "Netscape cookies.txt——制表符分隔行。Mac 应用 Cookie 图标复制的格式。",
        "A raw cookie header, like name=value; name2=value2. This works, but it leaves out details, so JSON or Netscape is better.": "原始 Cookie 头，如 name=value; name2=value2。能用，但细节不全，JSON 或 Netscape 更好。",
        "With “Choose a file…” (only .json files can be picked):": "用“选择文件…”（只能选 .json 文件）：",
        "A Muse Switcher plain backup file — all its accounts are added, duplicates skipped.": "Muse Switcher 明文备份文件——其中账号全部添加，重复的跳过。",
        "A .json file holding one account's cookies.": "装一个账号 Cookie 的 .json 文件。",
        "If something goes wrong": "出问题时",
        "“No cookies found”": "“未找到 Cookie”",
        "The box was empty, only part of the text got copied, or a backup file was pasted as text. Copy again and paste everything without editing it. A backup file goes through “Choose a file…”, not the box.": "框是空的、只复制了部分文本，或备份文件被当文本粘贴。重新全选复制粘贴，不要改。备份文件走“选择文件…”，不走框。",
        "It still asks me to log in": "它仍让我登录",
        "The cookies are old or expired, the account was not logged in when you copied, or only some cookies came along. Easiest fix: just log in once inside this app. Or log in on the Mac or in the browser first, then copy fresh cookies — all of them — and import again.": "Cookie 旧了或过期、复制时账号未登录，或只带了部分 Cookie。最简单：直接在本应用登录一次。或先在 Mac/浏览器登录，再复制新鲜的全部 Cookie 重新导入。",
        "It opened the wrong account": "它打开了错账号",
        "The cookies came from a different account or browser profile. On the Mac, click the right account before the cookie icon. In a browser, check who is logged in on muse.ai before you export.": "Cookie 来自不同账号或浏览器配置。Mac 上先点对账号再点 Cookie 图标。浏览器里导出前确认 muse.ai 登录的是谁。",
        "My file is greyed out": "我的文件是灰的",
        "The file picker only takes .json. For a .txt file, open it, copy everything, and paste it into the box instead. An encrypted .musebackup file is not accepted here — export the plain JSON backup instead.": "文件选择器只接受 .json。.txt 文件打开全选复制，粘进框。加密 .musebackup 不接受——导出明文 JSON 备份。",
        "The pasted text looks like gibberish": "粘贴的文本像乱码",
        "That is normal. Cookies are meant for computers, not people. Leave the text exactly as it is.": "正常。Cookie 是给电脑的，不是给人看的。文本原样保留。",
        "How to get a proxy": "如何获取代理",
        "What is a dedicated proxy?": "专用代理是什么？",
        "A go-between server for one account. That account's traffic leaves through the proxy's address (its IP) instead of your phone's, like the account is sitting in another city or country. Give each account its own proxy and they no longer share one IP. Accounts without a proxy keep using your normal connection.": "给单个账号用的中转服务器。该账号的流量经代理地址（IP）出去，而不是手机的 IP，像账号在别的城市或国家。每个账号用自己的代理，就不再共用一个 IP。没设代理的账号照常用你的网络。",
        "Never use a free proxy for a logged-in account": "已登录账号绝不要用免费代理",
        "Whoever runs the proxy can see which sites the account connects to and when, and a dishonest one can tamper with unencrypted traffic or harvest sessions. Free proxies are also shared by thousands of strangers, so their IP is usually already flagged, slow, or banned. A proxy you pay a known provider for is the only kind worth putting a login behind.": "运行代理的人能看到账号连哪些网站、何时连，不诚实的还能篡改未加密流量或窃取会话。免费代理也被成千上万陌生人共用，IP 通常已被标记、慢或被封。向知名服务商付费买的代理，才值得放登录。",
        "Buying one (residential is the usual choice)": "购买（通常选住宅代理）",
        "Pick a proxy provider and a plan. For Muse accounts most people buy residential proxies — addresses that look like normal home internet — ideally static (the same IP every day) rather than rotating, so the account's location does not jump around.": "选代理服务商和套餐。Muse 账号多买住宅代理——像普通家庭网络的地址——最好静态（每天同一 IP）而非轮换，账号位置不跳。",
        "Choose the country or city you want the account to appear from, and how many proxies you need — one per account you want to separate.": "选你想让账号出现的国家或城市，以及需要几个代理——每个要分开的账号一个。",
        "The provider gives you a host, a port, and usually a username and password, often as one line like this:": "服务商给你主机、端口，通常还有用户名密码，常是一行如：",
        "HTTP and SOCKS5 both work here. If the provider offers both for the same proxy, either is fine on iPhone — use the host and port that match the type you pick, they are often different ports.": "HTTP 和 SOCKS5 都可用。若服务商同一代理两者都提供，iPhone 上任选——用与所选类型匹配的主机和端口，端口常不同。",
        "Some providers authenticate by IP whitelist instead of a password: you register your own IP with them and leave username and password empty here. That breaks when your IP changes (mobile data changes it often), so username + password is easier on a phone.": "有些服务商用 IP 白名单认证而非密码：向他们登记你的 IP，这里用户名密码留空。IP 变就失效（移动数据常变），手机上用户名+密码更省事。",
        "Putting it on an account": "把它放到账号上",
        "On the dashboard, long-press the account's card and tap “Dedicated proxy…”. Or tap Manage, then the … menu on the account's row. You can also paste a proxy address while adding a new account, so even the first sign-in uses it.": "在主页长按账号卡，点“专用代理…”。或点管理，再点账号行 … 菜单。添加新账号时也可粘贴代理地址，首次登录就用它。",
        "Paste the whole line from your provider into “Paste what your provider gave you” and tap “Fill the fields from this”. Check the filled host, port, type and username look right.": "把服务商给的整行粘进“粘贴服务商给你的内容”，点“用它填充字段”。检查填充的主机、端口、类型和用户名是否正确。",
        "Tap “Test connection”. “Proxy reachable” with a time in ms means the address and password work. Anything else, fix the fields before saving — the troubleshooting below covers the usual causes.": "点“测试连接”。“Proxy reachable”带 ms 时间表示地址密码可用。其他情况，保存前修字段——下方排查涵盖常见原因。",
        "Make sure the switch at the top is on, then Save. The account's card now shows a “Dedicated proxy” badge with the endpoint.": "确保顶部开关打开，再保存。账号卡会显示带端点的“专用代理”徽标。",
        "Open the account. Its page reloads once so everything — sign-in, chats, quota, group chats — goes through the proxy from then on. Your login is kept.": "打开账号。页面重载一次，之后一切——登录、聊天、额度、群聊——都走代理。登录保留。",
        "The password is stored in this iPhone's Keychain only. It is not in the cookie backup file, so after moving accounts to another device you type the proxy password there once more.": "密码只存本机钥匙串。不在 Cookie 备份文件中，移账号到另一设备后在那里再输一次代理密码。",
        "Test says “Proxy unavailable”": "测试“Proxy unavailable”",
        "The host, port, username or password is wrong, the proxy plan expired, or the provider only allows whitelisted IPs. Copy the line from the provider again exactly, check the type (HTTP vs SOCKS5) matches the port, and confirm the plan is still active.": "主机、端口、用户名或密码错，代理套餐过期，或服务商只许白名单 IP。重新原样复制服务商那行，确认类型（HTTP 与 SOCKS5）与端口匹配，套餐仍有效。",
        "The account page will not load at all": "账号页完全不加载",
        "That is this app refusing to fall back to your real IP when the proxy is down — by design, so the account never leaks its real location by accident. Fix the proxy, or turn its switch off to use your normal connection again.": "那是应用在代理挂时拒绝回落真实 IP——故意设计，账号不会意外泄露真实位置。修代理，或关其开关恢复正常连接。",
        "It asks me to sign in again": "它让我重新登录",
        "A new IP can look like a new location to Muse, so a fresh sign-in or a security check the first time is normal. Sign in once through the proxy and it settles. Avoid switching one account between many IPs.": "新 IP 在 Muse 看来像新地点，首次要重新登录或安全验证很正常。用代理登录一次就稳了。别让一个账号在多个 IP 间跳。",
        "Everything is slow": "一切都很慢",
        "Pick a proxy city closer to you, or a static residential plan instead of a rotating one. The test button's ms number is a quick way to compare.": "选离你近的代理城市，或静态住宅套餐而非轮换。测试按钮的 ms 数可快速对比。",
        "Update v%@ available": "更新 v%@ 可用",
        "You have v%@. On iOS the new version still installs via Sideloadly, AltStore or Xcode.": "你有 v%@。iOS 上新版仍经 Sideloadly、AltStore 或 Xcode 安装。",
        "Opens the v%@ release page in Safari": "在 Safari 打开 v%@ 发布页",
        "%@ — %@%% left": "%@ — 剩 %@%%",
        "%@%% left": "剩 %@%%",
        "1 account": "1 账号",
        "%@ accounts": "%@ 账号",
        "%@ logged in · %@ quota checked": "%@ 已登录 · %@ 已查额度",
        "%@ of %@": "%@/%@",
        "No accounts match \"%@\"": "无匹配“%@”",
        "Try a different name or email, or clear the search to see all %@ accounts.": "换名字或邮箱，或清除搜索看全部 %@ 个账号。",
        "Auto-approve %@ — tool Allow buttons are clicked automatically": "自动批准 %@ — 工具 Allow 按钮自动点击",
        "Turn off auto-approve (%@)": "关闭自动批准（%@）",
        "Auto-approve %@": "自动批准 %@",
        "Auto-approve for %@?": "%@ 自动批准？",
        "Auto-approve %@ — turn off": "自动批准 %@ — 关闭",
        "Delete %@": "删除 %@",
        "Checked %@": "已查 %@",
        " · last opened %@": " · 上次开 %@",
        "Imported %@ account(s) with %@ cookies, skipped %@ duplicate(s).": "已导入 %@ 个账号、%@ 个 Cookie，跳过 %@ 个重复。",
        "Update v%@ available — see the banner at the top.": "更新 v%@ 可用——看顶部横幅。",
        "You're on the latest version (%@).": "你已是最新版（%@）。",
        "Actions for %@": "%@ 的操作",
        "%@ cookies": "%@ Cookie",
        "Delete (%@)": "删除(%@)",
        "Delete %@ selected accounts": "删除所选 %@ 个账号",
        "%@ of %@ selected": "已选 %@/%@",
        "Delete %@ accounts?": "删除 %@ 账号？",
        "Delete %@ accounts": "删除 %@ 账号",
        "Proxy — %@": "代理—%@",
        "Switch account, currently %@": "切换账号，当前 %@",
        "Account %@": "账号 %@",
        "Delete “%@”": "删除“%@”",
        "The group and its whole message history (%@ %@), shared context and skills are removed from this iPhone. The accounts themselves, and the chats inside muse.ai, are untouched. This cannot be undone.": "该群及其全部消息历史（%@ %@）、共享背景和技能从本机删除。账号本身和 muse.ai 内聊天不受影响，无法撤销。",
        "message": "消息",
        "messages": "消息",
        "“%@” starts over: its messages here are cleared and every member is re-briefed on the next send. Members, roles and skills stay. Nothing is deleted inside the accounts' own muse.ai chats.": "“%@”重来：这里消息清除，下次发送每位成员重新简报。成员、角色和技能保留。账号自己 muse.ai 聊天内不删任何东西。",
        "“%@” is running — keep this screen open. You can read any group meanwhile, but sending waits until this round finishes, and Close is paused so the pages stay alive.": "“%@”运行中——保持此页打开。可看任何群，但发送等本轮结束，关闭也暂停以保持页面存活。",
        "%@ members": "%@ 成员",
        "%@ member": "%@ 成员",
        " · %@ no longer in the app": " · %@ 已不在应用中",
        " · %@ removed — edit to tidy up": " · %@ 已移除，编辑清理",
        "Options for %@": "%@ 的选项",
        "Move %@ earlier": "把 %@ 前移",
        "Move %@ later": "把 %@ 后移",
        "%@ picked": "已选 %@",
        "%@ former %@ deleted from the app and will be dropped when you save. Their old messages stay in the thread under their name.": "%@ 位原成员 %@ 将在保存时从应用删除。他们的旧消息保留在对话中，仍显示原名。",
        "member was": "成员曾",
        "members were": "成员曾",
        "1 hop": "1 跳",
        "%@ hops": "%@ 跳",
        "Over the %@-character limit the Mac app uses — trim it to save. Nothing is cut off behind your back.": "超过 Mac 应用用的 %@ 字上限——删减后保存。不会背着你截断。",
        "Background every member should know, up to %@ characters. It is sent into each account's open chat, so keep secrets you would not type there out of it.": "所有成员都应知道的背景，最多 %@ 字。它会发进每个账号打开的聊天，所以别放你不会在那里输入的秘密。",
        "%@ on": "%@开",
        "%@ enabled": "%@ 启用",
        "%@ characters": "%@ 字",
        "Collaboration mode: %@": "协作模式：%@",
        "Working — keep this screen open. Up to %@ accounts answer at once, the rest queue. The composer unlocks when the round ends.": "工作中——保持此页打开。最多 %@ 个账号同时回答，其余排队。本轮结束输入框解锁。",
        "Queued — starts when a slot frees up. Only %@ accounts run at once, so nobody is left fighting for memory.": "排队——有空位再开始。一次只运行 %@ 个账号，没人抢内存。",
        "At most %@ accounts run at the same time — every one is a full desktop muse.ai, which is real memory on a phone. The rest queue and start as slots free up.": "最多 %@ 个账号同时运行——每个都是完整桌面版 muse.ai，很占手机内存。其余排队，有空位再开始。",
        "Handoff %@": "交接 %@",
        "To %@": "给%@",
        "%@ and its saved session cookies and quota are removed from this iPhone. This cannot be undone.": "%@ 及其保存的会话 Cookie 和额度将从本机删除，无法撤销。",
        "%@ — these %@ accounts, their saved session cookies and quota are removed from this iPhone. This cannot be undone.": "%@ — 这 %@ 个账号及其保存的会话 Cookie 和额度将从本机删除，无法撤销。",
        " and %@ more": " 等%@个",
        " and ": " 和 ",
        ", and ": ",和 ",
        "account": "账号",
        "skill": "技",
        "skills": "技能",
        "on": "menyala",
        "created": "创建",
        "active": "活跃",
        "archived, read-only": "已归档，只读",
        ", running": "，运行",
        "Your draft is still here.": "你的草稿还在。",
        "Dedicated proxy on, %@, %@ port %@": "专用代理开 %@ %@端口%@",
        "%@, %@, %@ members, %@ messages%@": "%@、%@、%@ 成员、%@ 消息%@",
        "%@ members · %@ missing": "%@ 名成员 · 缺 %@",
        "\"%@\" does not look like a host. Use only the address, without http://, a port, or a path — for example gate.example.com.": "“%@”不像主机地址。只填地址，不要 http://、端口或路径，例如 gate.example.com。",
    ]
}
