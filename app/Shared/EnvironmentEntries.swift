import SwiftUI

// MARK: - EnvironmentValues / FocusedValues 的键
//
// 原实现用 `@Entry` 宏（SwiftUI 6 / iOS 18 的 Swift 宏，SDK 17 起才有）一行声明一个
// 环境值。SDK 16 的 SwiftUI 没有这个宏，扩展里的 `@Entry var x = …` 退化成
// 「扩展里放存储属性」，编译不过。这里展开成原来的写法：一个 Key 类型加一个
// 计算属性，读写都走下标，语义与 `@Entry` 生成的完全一致。
//
// 键名带 `DshEntry` 前缀，避免与系统键撞名。

// MARK: ConversationView

private struct DshEntrySplitSidebarKey: EnvironmentKey {
    static let defaultValue = SplitSidebar()
}

private struct DshEntryWorkbenchInSheetKey: EnvironmentKey {
    static let defaultValue = false
}

private struct DshEntryTimelineScrollKey: EnvironmentKey {
    static let defaultValue = TimelineScroll()
}

private struct DshEntryUserBubbleTintKey: EnvironmentKey {
    static let defaultValue: BubbleTint? = nil
}

private struct DshEntryConversationActionsKey: EnvironmentKey {
    static let defaultValue = ConversationActions()
}

extension EnvironmentValues {
    /// Set by the split view: what a conversation in its detail can do with the sidebar.
    var splitSidebar: SplitSidebar {
        get { self[DshEntrySplitSidebarKey.self] }
        set { self[DshEntrySplitSidebarKey.self] = newValue }
    }

    var workbenchInSheet: Bool {
        get { self[DshEntryWorkbenchInSheetKey.self] }
        set { self[DshEntryWorkbenchInSheetKey.self] = newValue }
    }

    var timelineScroll: TimelineScroll {
        get { self[DshEntryTimelineScrollKey.self] }
        set { self[DshEntryTimelineScrollKey.self] = newValue }
    }

    /// The user's own messages in a Bot's chat, in the Bot's colour; nil keeps the plain bubble.
    var userBubbleTint: BubbleTint? {
        get { self[DshEntryUserBubbleTintKey.self] }
        set { self[DshEntryUserBubbleTintKey.self] = newValue }
    }

    var conversationActions: ConversationActions {
        get { self[DshEntryConversationActionsKey.self] }
        set { self[DshEntryConversationActionsKey.self] = newValue }
    }
}

// MARK: MarkdownView

private struct DshEntryFileLinkScopeKey: EnvironmentKey {
    static let defaultValue: FileLinkScope? = nil
}

private struct DshEntryFileMentionsKey: EnvironmentKey {
    static let defaultValue: [String: String] = [:]
}

private struct DshEntryDrawnAsPictureKey: EnvironmentKey {
    static let defaultValue = false
}

private struct DshEntryBrowserLinksKey: EnvironmentKey {
    static let defaultValue: BrowserLinks? = nil
}

extension EnvironmentValues {
    var fileLinkScope: FileLinkScope? {
        get { self[DshEntryFileLinkScopeKey.self] }
        set { self[DshEntryFileLinkScopeKey.self] = newValue }
    }

    var fileMentions: [String: String] {
        get { self[DshEntryFileMentionsKey.self] }
        set { self[DshEntryFileMentionsKey.self] = newValue }
    }

    /// Drawn into a picture (「分享为图片」): nothing scrolls or folds away, and nothing is there to tap.
    var drawnAsPicture: Bool {
        get { self[DshEntryDrawnAsPictureKey.self] }
        set { self[DshEntryDrawnAsPictureKey.self] = newValue }
    }

    var browserLinks: BrowserLinks? {
        get { self[DshEntryBrowserLinksKey.self] }
        set { self[DshEntryBrowserLinksKey.self] = newValue }
    }
}

// MARK: ImageViews

private struct DshEntrySessionModelKey: EnvironmentKey {
    static let defaultValue: SessionModel? = nil
}

extension EnvironmentValues {
    /// The open conversation, for rows that read its attachments (images) or act on it.
    var sessionModel: SessionModel? {
        get { self[DshEntrySessionModelKey.self] }
        set { self[DshEntrySessionModelKey.self] = newValue }
    }
}

// MARK: Theme

private struct DshEntrySystemListsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// 设置 and the pages under it wear the system's own list look: its background and separators.
    var systemLists: Bool {
        get { self[DshEntrySystemListsKey.self] }
        set { self[DshEntrySystemListsKey.self] = newValue }
    }
}

// MARK: ShellCommands（FocusedValues）

private struct DshEntryWindowCommandsKey: FocusedValueKey {
    typealias Value = WindowCommands
}

private struct DshEntryWorkbenchCommandsKey: FocusedValueKey {
    typealias Value = WorkbenchCommands
}

extension FocusedValues {
    var windowCommands: WindowCommands? {
        get { self[DshEntryWindowCommandsKey.self] }
        set { self[DshEntryWindowCommandsKey.self] = newValue }
    }

    var workbenchCommands: WorkbenchCommands? {
        get { self[DshEntryWorkbenchCommandsKey.self] }
        set { self[DshEntryWorkbenchCommandsKey.self] = newValue }
    }
}
