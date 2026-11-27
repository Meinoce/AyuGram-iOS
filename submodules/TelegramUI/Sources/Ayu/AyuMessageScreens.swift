import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import ItemListUI
import AccountContext
import AlertUI
import PresentationDataUtils
import UndoUI

// MARK: - 1. Deleted Messages Viewer

private enum AyuDeletedSection: Int32 {
    case search
    case list
}

private enum AyuDeletedEntry: ItemListNodeEntry {
    case searchInput(PresentationTheme, String, String)
    case emptyNotice(PresentationTheme, String)
    case record(Int, PresentationTheme, AyuDeletedMessageRecord, String)

    var section: ItemListSectionId {
        switch self {
        case .searchInput:
            return AyuDeletedSection.search.rawValue
        case .emptyNotice, .record:
            return AyuDeletedSection.list.rawValue
        }
    }

    var stableId: Int64 {
        switch self {
        case .searchInput:
            return -10
        case .emptyNotice:
            return -5
        case let .record(_, _, rec, _):
            return rec.fakeId
        }
    }

    static func ==(lhs: AyuDeletedEntry, rhs: AyuDeletedEntry) -> Bool {
        switch lhs {
        case let .searchInput(lt, lp, lv):
            if case let .searchInput(rt, rp, rv) = rhs, lt === rt, lp == rp, lv == rv { return true }
            return false
        case let .emptyNotice(lt, ltext):
            if case let .emptyNotice(rt, rtext) = rhs, lt === rt, ltext == rtext { return true }
            return false
        case let .record(li, lt, lrec, lsub):
            if case let .record(ri, rt, rrec, rsub) = rhs, li == ri, lt === rt, lrec == rrec, lsub == rsub { return true }
            return false
        }
    }

    static func <(lhs: AyuDeletedEntry, rhs: AyuDeletedEntry) -> Bool {
        switch (lhs, rhs) {
        case (.searchInput, _):
            return true
        case (_, .searchInput):
            return false
        case (.emptyNotice, _):
            return true
        case (_, .emptyNotice):
            return false
        case let (.record(li, _, _, _), .record(ri, _, _, _)):
            return li < ri
        }
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let onQuery = arguments as? AyuDeletedMessagesActions
        switch self {
        case let .searchInput(_, placeholder, value):
            return ItemListSingleLineInputItem(
                presentationData: presentationData,
                title: NSAttributedString(),
                text: value,
                placeholder: placeholder,
                clearType: .always,
                sectionId: self.section,
                textUpdated: { text in
                    onQuery?.updateSearch(text)
                },
                action: {}
            )
        case let .emptyNotice(_, text):
            return ItemListTextItem(
                presentationData: presentationData,
                text: .plain(text),
                sectionId: self.section,
                textAlignment: .center
            )
        case let .record(_, _, record, subtitle):
            let body = record.text.isEmpty ? record.mediaSummary : record.text
            return ItemListMultilineTextItem(
                presentationData: presentationData,
                text: "\(subtitle)\n\(body)",
                enabledEntityTypes: .allUrl,
                sectionId: self.section,
                style: .blocks,
                action: {
                    onQuery?.openRecord(record)
                },
                longTapAction: {
                    onQuery?.copyRecord(record)
                }
            )
        }
    }
}

private final class AyuDeletedMessagesActions {
    let updateSearch: (String) -> Void
    let openRecord: (AyuDeletedMessageRecord) -> Void
    let copyRecord: (AyuDeletedMessageRecord) -> Void

    init(
        updateSearch: @escaping (String) -> Void,
        openRecord: @escaping (AyuDeletedMessageRecord) -> Void,
        copyRecord: @escaping (AyuDeletedMessageRecord) -> Void
    ) {
        self.updateSearch = updateSearch
        self.openRecord = openRecord
        self.copyRecord = copyRecord
    }
}

public func ayuDeletedMessagesController(context: AccountContext, peerId: PeerId, title: String) -> ViewController {
    let searchPromise = ValuePromise<String>("", ignoreRepeated: true)
    let refreshPipe = ValuePipe<Void>()
    var presentImpl: ((ViewController) -> Void)?
    var controllerRef: ViewController?

    let dateFormatter = DateFormatter()
    dateFormatter.dateFormat = "dd.MM.yy HH:mm:ss"

    let actions = AyuDeletedMessagesActions(
        updateSearch: { query in
            searchPromise.set(query)
        },
        openRecord: { record in
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let lang = presentationData.strings.baseLanguageCode
            var details = "\(record.authorName)\n"
            details += dateFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(record.date))) + "\n"
            if !record.mediaSummary.isEmpty {
                details += "Media: \(record.mediaSummary)\n"
            }
            if !record.forwardAuthor.isEmpty {
                details += "Fwd: \(record.forwardAuthor)\n"
            }
            if !record.localMediaPath.isEmpty {
                details += "Saved file: \((record.localMediaPath as NSString).lastPathComponent)\n"
            }
            if !record.text.isEmpty {
                details += "\n\(record.text)"
            }

            var alertActions: [TextAlertAction] = [
                TextAlertAction(type: .genericAction, title: presentationData.strings.Common_OK, action: {}),
                TextAlertAction(type: .defaultAction, title: presentationData.strings.Conversation_ContextMenuCopy, action: {
                    UIPasteboard.general.string = record.text.isEmpty ? record.mediaSummary : record.text
                    ayuPresentToast(on: controllerRef, text: AyuStrings.get("IDCopied", languageCode: lang), context: context)
                })
            ]
            if !record.localMediaPath.isEmpty, FileManager.default.fileExists(atPath: record.localMediaPath) {
                alertActions.append(TextAlertAction(type: .genericAction, title: "Share File", action: {
                    let url = URL(fileURLWithPath: record.localMediaPath)
                    let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                    context.sharedContext.applicationBindings.presentNativeController(activity)
                }))
            }
            let alert = textAlertController(context: context, title: AyuStrings.get("MessageDetails", languageCode: lang), text: details, actions: alertActions)
            presentImpl?(alert)
        },
        copyRecord: { record in
            let value = record.text.isEmpty ? record.mediaSummary : record.text
            UIPasteboard.general.string = value
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let lang = presentationData.strings.baseLanguageCode
            ayuPresentToast(on: controllerRef, text: AyuStrings.get("IDCopied", languageCode: lang), context: context)
        }
    )

    let stateSignal = combineLatest(
        context.sharedContext.presentationData,
        searchPromise.get(),
        AyuDatabase.shared.changes |> map { Optional<Void>.some(()) } |> restart(with: nil),
        refreshPipe.signal() |> map { Optional<Void>.some(()) } |> restart(with: nil)
    )
    |> map { presentationData, query, _, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        let records = AyuDatabase.shared.deletedMessages(
            userId: context.account.peerId.toInt64(),
            dialogId: peerId.toInt64(),
            searchQuery: query,
            limit: 300
        )

        var entries: [AyuDeletedEntry] = [
            .searchInput(presentationData.theme, presentationData.strings.Common_Search, query)
        ]
        if records.isEmpty {
            entries.append(.emptyNotice(presentationData.theme, AyuStrings.get("NoDeletedMessages", languageCode: lang)))
        } else {
            for (index, rec) in records.enumerated() {
                let dateStr = dateFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(rec.date)))
                let mark = AyuSettings.shared.data.deletedMark
                let mediaBadge = rec.mediaSummary.isEmpty ? "" : " [\(rec.mediaSummary)]"
                let savedFileBadge = rec.localMediaPath.isEmpty ? "" : " 📎"
                let header = "\(mark) \(rec.authorName) • \(dateStr)\(mediaBadge)\(savedFileBadge)"
                entries.append(.record(index, presentationData.theme, rec, header))
            }
        }

        let rightButton: ItemListNavigationButton? = records.isEmpty ? nil : ItemListNavigationButton(
            content: .text(AyuStrings.get("ClearDeleted", languageCode: lang)),
            style: .regular,
            enabled: true,
            action: {
                AyuDatabase.shared.clearDeletedMessages(userId: context.account.peerId.toInt64(), dialogId: peerId.toInt64())
                refreshPipe.putNext(Void())
            }
        )

        let controllerState = ItemListControllerState(
            presentationData: ItemListPresentationData(presentationData),
            title: .text("\(AyuStrings.get("ViewDeleted", languageCode: lang)): \(title)"),
            leftNavigationButton: nil,
            rightNavigationButton: rightButton,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)
        )
        let listState = ItemListNodeState(
            presentationData: ItemListPresentationData(presentationData),
            entries: entries,
            style: .blocks
        )
        return (controllerState, (listState, actions))
    }

    let controller = ItemListController(context: context, state: stateSignal)
    controllerRef = controller
    presentImpl = { [weak controller] vc in
        controller?.present(vc, in: .window(.root))
    }
    return controller
}

private extension Signal {
    func restart(with initial: Element) -> Signal<Element, Error> {
        return Signal<Element, Error> { subscriber in
            subscriber.putNext(initial)
            return self.start(next: { value in
                subscriber.putNext(value)
            }, error: { err in
                subscriber.putError(err)
            }, completed: {
                subscriber.putCompletion()
            })
        }
    }
}

// MARK: - 2. All Saved Deleted Dialogs Overview

private enum AyuDialogsEntry: ItemListNodeEntry {
    case empty(PresentationTheme, String)
    case dialog(Int, PresentationTheme, Int64, String, Int)

    var section: ItemListSectionId { return 0 }

    var stableId: Int64 {
        switch self {
        case .empty: return -1
        case let .dialog(_, _, did, _, _): return did
        }
    }

    static func ==(lhs: AyuDialogsEntry, rhs: AyuDialogsEntry) -> Bool {
        switch lhs {
        case let .empty(lt, ls):
            if case let .empty(rt, rs) = rhs, lt === rt, ls == rs { return true }
            return false
        case let .dialog(li, lt, ldid, ltitle, lcnt):
            if case let .dialog(ri, rt, rdid, rtitle, rcnt) = rhs, li == ri, lt === rt, ldid == rdid, ltitle == rtitle, lcnt == rcnt { return true }
            return false
        }
    }

    static func <(lhs: AyuDialogsEntry, rhs: AyuDialogsEntry) -> Bool {
        switch (lhs, rhs) {
        case (.empty, _): return true
        case (_, .empty): return false
        case let (.dialog(li, _, _, _, _), .dialog(ri, _, _, _, _)): return li < ri
        }
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let onSelect = arguments as? ((Int64, String) -> Void)
        switch self {
        case let .empty(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section, textAlignment: .center)
        case let .dialog(_, _, did, title, count):
            return ItemListDisclosureItem(
                presentationData: presentationData,
                title: title,
                label: "\(count)",
                sectionId: self.section,
                style: .blocks,
                action: {
                    onSelect?(did, title)
                }
            )
        }
    }
}

public func ayuAllDeletedDialogsController(context: AccountContext) -> ViewController {
    var pushImpl: ((ViewController) -> Void)?
    let openDialog: (Int64, String) -> Void = { rawPeerId, title in
        let peerId = PeerId(rawPeerId)
        pushImpl?(ayuDeletedMessagesController(context: context, peerId: peerId, title: title))
    }

    let stateSignal = combineLatest(
        context.sharedContext.presentationData,
        AyuDatabase.shared.changes |> map { Optional<Void>.some(()) } |> restart(with: nil)
    )
    |> mapToSignal { presentationData, _ -> Signal<(ItemListControllerState, (ItemListNodeState, Any)), NoError> in
        let summary = AyuDatabase.shared.allDeletedDialogsSummary(userId: context.account.peerId.toInt64())
        return context.account.postbox.transaction { transaction -> [Int64: String] in
            var map: [Int64: String] = [:]
            for item in summary {
                if let peer = transaction.getPeer(PeerId(item.dialogId)) {
                    let enginePeer = EnginePeer(peer)
                    map[item.dialogId] = enginePeer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
                }
            }
            return map
        }
        |> map { titles -> (ItemListControllerState, (ItemListNodeState, Any)) in
            let lang = presentationData.strings.baseLanguageCode
            var entries: [AyuDialogsEntry] = []
            if summary.isEmpty {
                entries.append(.empty(presentationData.theme, AyuStrings.get("NoDeletedMessages", languageCode: lang)))
            } else {
                for (idx, item) in summary.enumerated() {
                    let title = titles[item.dialogId] ?? "Chat \(item.dialogId)"
                    entries.append(.dialog(idx, presentationData.theme, item.dialogId, title, item.count))
                }
            }
            let controllerState = ItemListControllerState(
                presentationData: ItemListPresentationData(presentationData),
                title: .text(AyuStrings.get("ViewDeleted", languageCode: lang)),
                leftNavigationButton: nil,
                rightNavigationButton: nil,
                backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)
            )
            let listState = ItemListNodeState(
                presentationData: ItemListPresentationData(presentationData),
                entries: entries,
                style: .blocks
            )
            return (controllerState, (listState, openDialog))
        }
    }

    let controller = ItemListController(context: context, state: stateSignal)
    pushImpl = { [weak controller] vc in
        controller?.push(vc)
    }
    return controller
}

// MARK: - 3. Edits History Viewer

private enum AyuEditsEntry: ItemListNodeEntry {
    case notice(PresentationTheme, String)
    case revision(Int, PresentationTheme, AyuEditedMessageRecord, String)

    var section: ItemListSectionId { return 0 }
    var stableId: Int64 {
        switch self {
        case .notice: return -1
        case let .revision(_, _, rec, _): return rec.fakeId
        }
    }

    static func ==(lhs: AyuEditsEntry, rhs: AyuEditsEntry) -> Bool {
        switch lhs {
        case let .notice(lt, ls):
            if case let .notice(rt, rs) = rhs, lt === rt, ls == rs { return true }
            return false
        case let .revision(li, lt, lrec, ls):
            if case let .revision(ri, rt, rrec, rs) = rhs, li == ri, lt === rt, lrec == rrec, ls == rs { return true }
            return false
        }
    }

    static func <(lhs: AyuEditsEntry, rhs: AyuEditsEntry) -> Bool {
        switch (lhs, rhs) {
        case (.notice, _): return true
        case (_, .notice): return false
        case let (.revision(li, _, _, _), .revision(ri, _, _, _)): return li < ri
        }
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let onCopy = arguments as? ((String) -> Void)
        switch self {
        case let .notice(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section, textAlignment: .center)
        case let .revision(_, _, rec, label):
            let body = rec.text.isEmpty ? rec.mediaSummary : rec.text
            return ItemListMultilineTextItem(
                presentationData: presentationData,
                text: "\(label)\n\(body)",
                enabledEntityTypes: .allUrl,
                sectionId: self.section,
                style: .blocks,
                action: {
                    onCopy?(body)
                }
            )
        }
    }
}

public func ayuEditsHistoryController(context: AccountContext, message: Message) -> ViewController {
    var controllerRef: ViewController?
    let onCopy: (String) -> Void = { text in
        UIPasteboard.general.string = text
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let lang = presentationData.strings.baseLanguageCode
        ayuPresentToast(on: controllerRef, text: AyuStrings.get("IDCopied", languageCode: lang), context: context)
    }

    let formatter = DateFormatter()
    formatter.dateFormat = "dd.MM.yy HH:mm:ss"

    let stateSignal = context.sharedContext.presentationData
    |> map { presentationData -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        let revisions = AyuDatabase.shared.editedMessages(
            userId: context.account.peerId.toInt64(),
            dialogId: message.id.peerId.toInt64(),
            messageId: message.id.id
        )
        var entries: [AyuEditsEntry] = []
        if revisions.isEmpty {
            entries.append(.notice(presentationData.theme, AyuStrings.get("NoEditsHistory", languageCode: lang)))
        } else {
            for (idx, rec) in revisions.enumerated() {
                let ts = formatter.string(from: Date(timeIntervalSince1970: TimeInterval(rec.editDate)))
                entries.append(.revision(idx, presentationData.theme, rec, "#\(revisions.count - idx) • \(ts)"))
            }
        }
        let controllerState = ItemListControllerState(
            presentationData: ItemListPresentationData(presentationData),
            title: .text(AyuStrings.get("EditsHistory", languageCode: lang)),
            leftNavigationButton: nil,
            rightNavigationButton: nil,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)
        )
        let listState = ItemListNodeState(
            presentationData: ItemListPresentationData(presentationData),
            entries: entries,
            style: .blocks
        )
        return (controllerState, (listState, onCopy))
    }

    let controller = ItemListController(context: context, state: stateSignal)
    controllerRef = controller
    return controller
}

// MARK: - 4. Message Details Screen

private enum AyuDetailsEntry: ItemListNodeEntry {
    case row(Int, PresentationTheme, String, String)

    var section: ItemListSectionId { return 0 }
    var stableId: Int {
        switch self {
        case let .row(idx, _, _, _): return idx
        }
    }

    static func ==(lhs: AyuDetailsEntry, rhs: AyuDetailsEntry) -> Bool {
        if case let .row(li, lt, lk, lv) = lhs, case let .row(ri, rt, rk, rv) = rhs {
            return li == ri && lt === rt && lk == rk && lv == rv
        }
        return false
    }

    static func <(lhs: AyuDetailsEntry, rhs: AyuDetailsEntry) -> Bool {
        if case let .row(li, _, _, _) = lhs, case let .row(ri, _, _, _) = rhs {
            return li < ri
        }
        return false
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let onCopy = arguments as? ((String) -> Void)
        switch self {
        case let .row(_, _, key, val):
            return ItemListTextWithLabelItem(
                presentationData: presentationData,
                label: key,
                text: val,
                style: .blocks,
                enabledEntityTypes: [],
                multiline: true,
                sectionId: self.section,
                action: {
                    onCopy?(val)
                }
            )
        }
    }
}

public func ayuMessageDetailsController(context: AccountContext, message: Message) -> ViewController {
    var controllerRef: ViewController?
    let onCopy: (String) -> Void = { value in
        UIPasteboard.general.string = value
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let lang = presentationData.strings.baseLanguageCode
        ayuPresentToast(on: controllerRef, text: AyuStrings.get("IDCopied", languageCode: lang), context: context)
    }

    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"

    let stateSignal = context.sharedContext.presentationData
    |> map { presentationData -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        var rows: [(String, String)] = []
        rows.append(("Message ID", "\(message.id.id)"))
        if let tgId = AyuPeerUtils.formattedPeerId(message.id.peerId, mode: .telegramApi) {
            rows.append(("Dialog ID (Telegram API)", tgId))
        }
        if let botId = AyuPeerUtils.formattedPeerId(message.id.peerId, mode: .botApi) {
            rows.append(("Dialog ID (Bot API)", botId))
        }
        if let author = message.author {
            rows.append(("Author", "\(EnginePeer(author).displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)) (\(author.id.id._internalGetInt64Value()))"))
            if let created = AyuPeerUtils.estimatedCreationDate(peerId: author.id, languageCode: lang) {
                rows.append((AyuStrings.get("AccountCreationDate", languageCode: lang), created))
            }
        }
        rows.append(("Date", formatter.string(from: Date(timeIntervalSince1970: TimeInterval(message.timestamp)))))
        for attr in message.attributes {
            if let editAttr = attr as? EditedMessageAttribute {
                rows.append(("Edited Date", formatter.string(from: Date(timeIntervalSince1970: TimeInterval(editAttr.date)))))
            } else if let viewsAttr = attr as? ViewCountMessageAttribute {
                rows.append(("Views", "\(viewsAttr.count)"))
            } else if let fwdAttr = attr as? ForwardSourceInfoAttribute {
                rows.append(("Forward Source Msg ID", "\(fwdAttr.messageId.id)"))
            }
        }
        if let fwdInfo = message.forwardInfo {
            let fwdName = fwdInfo.author.map { EnginePeer($0).displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder) } ?? (fwdInfo.authorSignature ?? "Unknown")
            rows.append(("Forwarded From", fwdName))
        }
        if let reply = message.replyToMessageId {
            rows.append(("Reply To Msg ID", "\(reply.id)"))
        }
        if let groupedId = message.groupingKey {
            rows.append(("Grouped ID", "\(groupedId)"))
        }
        if let spyRead = AyuDatabase.shared.spyReadDate(userId: context.account.peerId.toInt64(), dialogId: message.id.peerId.toInt64(), messageId: message.id.id) {
            rows.append((AyuStrings.get("SpySaveReadMarks", languageCode: lang), formatter.string(from: Date(timeIntervalSince1970: TimeInterval(spyRead)))))
        }
        if let authorId = message.author?.id, let spyOnline = AyuDatabase.shared.spyLocalOnlineDate(peerId: authorId.toInt64()) {
            rows.append((AyuStrings.get("SpySaveLocalOnline", languageCode: lang), formatter.string(from: Date(timeIntervalSince1970: TimeInterval(spyOnline)))))
        }

        let entries = rows.enumerated().map { idx, pair in
            AyuDetailsEntry.row(idx, presentationData.theme, pair.0, pair.1)
        }
        let controllerState = ItemListControllerState(
            presentationData: ItemListPresentationData(presentationData),
            title: .text(AyuStrings.get("MessageDetails", languageCode: lang)),
            leftNavigationButton: nil,
            rightNavigationButton: nil,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)
        )
        let listState = ItemListNodeState(
            presentationData: ItemListPresentationData(presentationData),
            entries: entries,
            style: .blocks
        )
        return (controllerState, (listState, onCopy))
    }

    let controller = ItemListController(context: context, state: stateSignal)
    controllerRef = controller
    return controller
}

// MARK: - 5. Quick Regex Filter Screen (from Context Menu)

private final class AyuQuickFilterActions {
    let updatePattern: (String) -> Void
    let toggleCaseInsensitive: (Bool) -> Void
    let toggleReversed: (Bool) -> Void
    let toggleShared: (Bool) -> Void

    init(
        updatePattern: @escaping (String) -> Void,
        toggleCaseInsensitive: @escaping (Bool) -> Void,
        toggleReversed: @escaping (Bool) -> Void,
        toggleShared: @escaping (Bool) -> Void
    ) {
        self.updatePattern = updatePattern
        self.toggleCaseInsensitive = toggleCaseInsensitive
        self.toggleReversed = toggleReversed
        self.toggleShared = toggleShared
    }
}

private enum AyuQuickFilterEntry: ItemListNodeEntry {
    case pattern(PresentationTheme, String, String)
    case caseInsensitive(PresentationTheme, String, Bool)
    case reversed(PresentationTheme, String, Bool)
    case isShared(PresentationTheme, String, Bool)

    var section: ItemListSectionId { return 0 }
    var stableId: Int {
        switch self {
        case .pattern: return 0
        case .caseInsensitive: return 1
        case .reversed: return 2
        case .isShared: return 3
        }
    }

    static func ==(lhs: AyuQuickFilterEntry, rhs: AyuQuickFilterEntry) -> Bool {
        switch lhs {
        case let .pattern(lt, lp, lv):
            if case let .pattern(rt, rp, rv) = rhs, lt === rt, lp == rp, lv == rv { return true }
            return false
        case let .caseInsensitive(lt, ltitle, lv):
            if case let .caseInsensitive(rt, rtitle, rv) = rhs, lt === rt, ltitle == rtitle, lv == rv { return true }
            return false
        case let .reversed(lt, ltitle, lv):
            if case let .reversed(rt, rtitle, rv) = rhs, lt === rt, ltitle == rtitle, lv == rv { return true }
            return false
        case let .isShared(lt, ltitle, lv):
            if case let .isShared(rt, rtitle, rv) = rhs, lt === rt, ltitle == rtitle, lv == rv { return true }
            return false
        }
    }

    static func <(lhs: AyuQuickFilterEntry, rhs: AyuQuickFilterEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let actions = arguments as! AyuQuickFilterActions
        switch self {
        case let .pattern(_, placeholder, text):
            return ItemListSingleLineInputItem(
                presentationData: presentationData,
                title: NSAttributedString(),
                text: text,
                placeholder: placeholder,
                clearType: .always,
                sectionId: self.section,
                textUpdated: { actions.updatePattern($0) },
                action: {}
            )
        case let .caseInsensitive(_, title, value):
            return ItemListSwitchItem(
                presentationData: presentationData,
                title: title,
                value: value,
                sectionId: self.section,
                style: .blocks,
                updated: { actions.toggleCaseInsensitive($0) }
            )
        case let .reversed(_, title, value):
            return ItemListSwitchItem(
                presentationData: presentationData,
                title: title,
                value: value,
                sectionId: self.section,
                style: .blocks,
                updated: { actions.toggleReversed($0) }
            )
        case let .isShared(_, title, value):
            return ItemListSwitchItem(
                presentationData: presentationData,
                title: title,
                value: value,
                sectionId: self.section,
                style: .blocks,
                updated: { actions.toggleShared($0) }
            )
        }
    }
}

public func ayuQuickFilterController(context: AccountContext, peerId: PeerId?, initialPattern: String?) -> ViewController {
    let escaped = initialPattern.map { NSRegularExpression.escapedPattern(for: $0) } ?? ""
    struct State: Equatable {
        var pattern: String
        var caseInsensitive: Bool
        var reversed: Bool
        var shared: Bool
    }
    let stateValue = Atomic<State>(value: State(
        pattern: escaped,
        caseInsensitive: true,
        reversed: false,
        shared: peerId == nil
    ))
    let statePromise = ValuePromise<State>(stateValue.with { $0 }, ignoreRepeated: true)

    var dismissImpl: (() -> Void)?
    var presentImpl: ((ViewController) -> Void)?

    let actions = AyuQuickFilterActions(
        updatePattern: { text in
            statePromise.set(stateValue.modify {
                var next = $0
                next.pattern = text
                return next
            })
        },
        toggleCaseInsensitive: { v in
            statePromise.set(stateValue.modify {
                var next = $0
                next.caseInsensitive = v
                return next
            })
        },
        toggleReversed: { v in
            statePromise.set(stateValue.modify {
                var next = $0
                next.reversed = v
                return next
            })
        },
        toggleShared: { v in
            statePromise.set(stateValue.modify {
                var next = $0
                next.shared = v
                return next
            })
        }
    )

    let stateSignal = combineLatest(context.sharedContext.presentationData, statePromise.get())
    |> map { presentationData, state -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        var entries: [AyuQuickFilterEntry] = [
            .pattern(presentationData.theme, AyuStrings.get("RegexFiltersPlaceholder", languageCode: lang), state.pattern),
            .caseInsensitive(presentationData.theme, AyuStrings.get("CaseInsensitiveExpression", languageCode: lang), state.caseInsensitive),
            .reversed(presentationData.theme, AyuStrings.get("ReversedExpression", languageCode: lang), state.reversed)
        ]
        if peerId != nil {
            entries.append(.isShared(presentationData.theme, AyuStrings.get("RegexFiltersShared", languageCode: lang), state.shared))
        }

        let rightButton = ItemListNavigationButton(
            content: .text(presentationData.strings.Common_Done),
            style: .bold,
            enabled: !state.pattern.isEmpty,
            action: {
                let current = stateValue.with { $0 }
                guard AyuFiltersManager.isValidRegex(current.pattern) else {
                    let alert = textAlertController(
                        context: context,
                        title: nil,
                        text: AyuStrings.get("RegexFiltersAddError", languageCode: lang),
                        actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]
                    )
                    presentImpl?(alert)
                    return
                }
                let record = AyuRegexFilterRecord(
                    id: UUID().uuidString,
                    text: current.pattern,
                    enabled: true,
                    reversed: current.reversed,
                    caseInsensitive: current.caseInsensitive,
                    dialogId: current.shared ? nil : peerId?.toInt64()
                )
                AyuDatabase.shared.upsertFilter(record)
                AyuFiltersManager.shared.rebuildCache()
                dismissImpl?()
            }
        )

        let controllerState = ItemListControllerState(
            presentationData: ItemListPresentationData(presentationData),
            title: .text(AyuStrings.get("RegexFiltersAdd", languageCode: lang)),
            leftNavigationButton: nil,
            rightNavigationButton: rightButton,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Cancel)
        )
        let listState = ItemListNodeState(
            presentationData: ItemListPresentationData(presentationData),
            entries: entries,
            style: .blocks
        )
        return (controllerState, (listState, actions))
    }

    let controller = ItemListController(context: context, state: stateSignal)
    dismissImpl = { [weak controller] in
        if let nav = controller?.navigationController as? NavigationController, nav.viewControllers.count > 1 {
            nav.popViewController(animated: true)
        } else {
            controller?.dismiss()
        }
    }
    presentImpl = { [weak controller] vc in
        controller?.present(vc, in: .window(.root))
    }
    return controller
}

// MARK: - 6. Message Shot Generator

public func ayuPresentMessageShot(context: AccountContext, message: Message, from controller: ViewController?) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let settings = AyuSettings.shared.data
    let lang = presentationData.strings.baseLanguageCode

    let authorName = message.author.map {
        EnginePeer($0).displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
    } ?? "Telegram"

    var body = message.text
    if body.isEmpty {
        for media in message.media {
            if media is TelegramMediaImage {
                body = "[Photo]"
            } else if let file = media as? TelegramMediaFile {
                if file.isSticker { body = file.stickerDisplayText ?? "[Sticker]" }
                else if file.isVoice { body = "[Voice Message]" }
                else if file.isVideo { body = "[Video]" }
                else { body = file.fileName ?? "[File]" }
            }
        }
    }
    if body.isEmpty {
        body = "[Message]"
    }

    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm • dd.MM.yyyy"
    let dateText = settings.shotShowDate ? formatter.string(from: Date(timeIntervalSince1970: TimeInterval(message.timestamp))) : ""

    let image = renderMessageShotImage(
        authorName: authorName,
        body: body,
        dateText: dateText,
        showBackground: settings.shotShowBackground,
        theme: presentationData.theme
    )

    let alert = textAlertController(
        context: context,
        title: AyuStrings.get("MessageShot", languageCode: lang),
        text: "\(authorName):\n\(String(body.prefix(160)))",
        actions: [
            TextAlertAction(type: .genericAction, title: AyuStrings.get("Cancel", languageCode: lang), action: {}),
            TextAlertAction(type: .defaultAction, title: presentationData.strings.Conversation_ContextMenuCopy, action: {
                UIPasteboard.general.image = image
                ayuPresentToast(on: controller, text: "Message Shot copied!", context: context)
            }),
            TextAlertAction(type: .genericAction, title: "Share", action: {
                let activity = UIActivityViewController(activityItems: [image], applicationActivities: nil)
                context.sharedContext.applicationBindings.presentNativeController(activity)
            })
        ]
    )
    controller?.present(alert, in: .window(.root))
}

private func renderMessageShotImage(
    authorName: String,
    body: String,
    dateText: String,
    showBackground: Bool,
    theme: PresentationTheme
) -> UIImage {
    let width: CGFloat = 900.0
    let padding: CGFloat = showBackground ? 64.0 : 24.0
    let bubblePadding: CGFloat = 32.0
    let textMaxWidth = width - (padding + bubblePadding) * 2.0

    let titleFont = UIFont.systemFont(ofSize: 30.0, weight: .semibold)
    let bodyFont = UIFont.systemFont(ofSize: 32.0, weight: .regular)
    let dateFont = UIFont.systemFont(ofSize: 22.0, weight: .regular)

    let bodyRect = (body as NSString).boundingRect(
        with: CGSize(width: textMaxWidth, height: 1800.0),
        options: [.usesLineFragmentOrigin, .usesFontLeading],
        attributes: [.font: bodyFont],
        context: nil
    )

    let dateHeight: CGFloat = dateText.isEmpty ? 0.0 : 34.0
    let bubbleHeight = bubblePadding * 2.0 + 42.0 + 12.0 + ceil(bodyRect.height) + (dateHeight > 0 ? 14.0 + dateHeight : 0.0)
    let totalHeight = padding * 2.0 + bubbleHeight
    let size = CGSize(width: width, height: max(240.0, totalHeight))

    let renderer = UIGraphicsImageRenderer(size: size)
    return renderer.image { ctx in
        let cg = ctx.cgContext
        if showBackground {
            let colors = [
                theme.list.itemAccentColor.cgColor,
                theme.chat.message.outgoing.bubble.withoutWallpaper.fill[0].cgColor
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 1.0]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            } else {
                theme.list.blocksBackgroundColor.setFill()
                cg.fill(CGRect(origin: .zero, size: size))
            }
        } else {
            UIColor.clear.setFill()
            cg.fill(CGRect(origin: .zero, size: size))
        }

        let bubbleRect = CGRect(x: padding, y: padding, width: width - padding * 2.0, height: bubbleHeight)
        let radius = CGFloat(AyuSettings.shared.data.messageBubbleRadius) * 1.5
        let bubblePath = UIBezierPath(roundedRect: bubbleRect, cornerRadius: max(12.0, radius))
        theme.chat.message.incoming.bubble.withoutWallpaper.fill[0].setFill()
        bubblePath.fill()

        var y = bubbleRect.minY + bubblePadding
        let x = bubbleRect.minX + bubblePadding
        (authorName as NSString).draw(
            at: CGPoint(x: x, y: y),
            withAttributes: [.font: titleFont, .foregroundColor: theme.list.itemAccentColor]
        )
        y += 42.0 + 12.0

        (body as NSString).draw(
            with: CGRect(x: x, y: y, width: textMaxWidth, height: ceil(bodyRect.height) + 4.0),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: bodyFont, .foregroundColor: theme.list.itemPrimaryTextColor],
            context: nil
        )
        y += ceil(bodyRect.height)

        if !dateText.isEmpty {
            y += 14.0
            (dateText as NSString).draw(
                at: CGPoint(x: x, y: y),
                withAttributes: [.font: dateFont, .foregroundColor: theme.list.itemSecondaryTextColor]
            )
        }
    }
}
