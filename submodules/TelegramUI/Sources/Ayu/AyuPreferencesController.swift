import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import AccountContext
import AlertUI
import PresentationDataUtils

// MARK: - Root Preferences Controller

private enum AyuRootSection: Int32 {
    case header
    case categories
    case links
}

private final class AyuMenuContextArguments {
    let context: AccountContext
    let push: (ViewController) -> Void
    let present: (ViewController) -> Void

    init(context: AccountContext, push: @escaping (ViewController) -> Void, present: @escaping (ViewController) -> Void) {
        self.context = context
        self.push = push
        self.present = present
    }
}

private enum AyuRootSafeEntry: ItemListNodeEntry {
    case headerInfo(PresentationTheme, String)
    case ghostQuickSwitch(PresentationTheme, String, Bool)
    case categoryGhost(PresentationTheme, String, String)
    case categorySpy(PresentationTheme, String, String)
    case categoryFilters(PresentationTheme, String, String)
    case categoryGeneral(PresentationTheme, String)
    case categoryAppearance(PresentationTheme, String, String)
    case categoryChats(PresentationTheme, String)
    case categoryOther(PresentationTheme, String)
    case linksHeader(PresentationTheme, String)
    case linkChannel(PresentationTheme, String)
    case linkChat(PresentationTheme, String)
    case linkDocs(PresentationTheme, String)

    var section: ItemListSectionId {
        switch self {
        case .headerInfo, .ghostQuickSwitch:
            return AyuRootSection.header.rawValue
        case .categoryGhost, .categorySpy, .categoryFilters, .categoryGeneral, .categoryAppearance, .categoryChats, .categoryOther:
            return AyuRootSection.categories.rawValue
        case .linksHeader, .linkChannel, .linkChat, .linkDocs:
            return AyuRootSection.links.rawValue
        }
    }

    var stableId: Int {
        switch self {
        case .headerInfo: return 0
        case .ghostQuickSwitch: return 1
        case .categoryGhost: return 10
        case .categorySpy: return 11
        case .categoryFilters: return 12
        case .categoryGeneral: return 13
        case .categoryAppearance: return 14
        case .categoryChats: return 15
        case .categoryOther: return 16
        case .linksHeader: return 20
        case .linkChannel: return 21
        case .linkChat: return 22
        case .linkDocs: return 23
        }
    }

    static func ==(lhs: AyuRootSafeEntry, rhs: AyuRootSafeEntry) -> Bool {
        switch lhs {
        case let .headerInfo(lt, ls):
            if case let .headerInfo(rt, rs) = rhs, lt === rt, ls == rs { return true }
            return false
        case let .ghostQuickSwitch(lt, ltitle, lv):
            if case let .ghostQuickSwitch(rt, rtitle, rv) = rhs, lt === rt, ltitle == rtitle, lv == rv { return true }
            return false
        case let .categoryGhost(lt, ltitle, llabel):
            if case let .categoryGhost(rt, rtitle, rlabel) = rhs, lt === rt, ltitle == rtitle, llabel == rlabel { return true }
            return false
        case let .categorySpy(lt, ltitle, llabel):
            if case let .categorySpy(rt, rtitle, rlabel) = rhs, lt === rt, ltitle == rtitle, llabel == rlabel { return true }
            return false
        case let .categoryFilters(lt, ltitle, llabel):
            if case let .categoryFilters(rt, rtitle, rlabel) = rhs, lt === rt, ltitle == rtitle, llabel == rlabel { return true }
            return false
        case let .categoryGeneral(lt, ltitle):
            if case let .categoryGeneral(rt, rtitle) = rhs, lt === rt, ltitle == rtitle { return true }
            return false
        case let .categoryAppearance(lt, ltitle, llabel):
            if case let .categoryAppearance(rt, rtitle, rlabel) = rhs, lt === rt, ltitle == rtitle, llabel == rlabel { return true }
            return false
        case let .categoryChats(lt, ltitle):
            if case let .categoryChats(rt, rtitle) = rhs, lt === rt, ltitle == rtitle { return true }
            return false
        case let .categoryOther(lt, ltitle):
            if case let .categoryOther(rt, rtitle) = rhs, lt === rt, ltitle == rtitle { return true }
            return false
        case let .linksHeader(lt, ltitle):
            if case let .linksHeader(rt, rtitle) = rhs, lt === rt, ltitle == rtitle { return true }
            return false
        case let .linkChannel(lt, ltitle):
            if case let .linkChannel(rt, rtitle) = rhs, lt === rt, ltitle == rtitle { return true }
            return false
        case let .linkChat(lt, ltitle):
            if case let .linkChat(rt, rtitle) = rhs, lt === rt, ltitle == rtitle { return true }
            return false
        case let .linkDocs(lt, ltitle):
            if case let .linkDocs(rt, rtitle) = rhs, lt === rt, ltitle == rtitle { return true }
            return false
        }
    }

    static func <(lhs: AyuRootSafeEntry, rhs: AyuRootSafeEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! AyuMenuContextArguments
        switch self {
        case let .headerInfo(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .ghostQuickSwitch(_, title, value):
            return ItemListSwitchItem(presentationData: presentationData, title: title, value: value, sectionId: self.section, style: .blocks, updated: { enabled in
                AyuSettings.shared.setGhostModeEnabled(enabled, accountPeerId: args.context.account.peerId)
            })
        case let .categoryGhost(_, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                args.push(ayuGhostPreferencesController(context: args.context))
            })
        case let .categorySpy(_, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                args.push(ayuSpyPreferencesController(context: args.context))
            })
        case let .categoryFilters(_, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                args.push(ayuFiltersPreferencesController(context: args.context))
            })
        case let .categoryGeneral(_, title):
            return ItemListDisclosureItem(presentationData: presentationData, title: title, label: "", sectionId: self.section, style: .blocks, action: {
                args.push(ayuGeneralPreferencesController(context: args.context))
            })
        case let .categoryAppearance(_, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                args.push(ayuAppearancePreferencesController(context: args.context))
            })
        case let .categoryChats(_, title):
            return ItemListDisclosureItem(presentationData: presentationData, title: title, label: "", sectionId: self.section, style: .blocks, action: {
                args.push(ayuChatsPreferencesController(context: args.context))
            })
        case let .categoryOther(_, title):
            return ItemListDisclosureItem(presentationData: presentationData, title: title, label: "", sectionId: self.section, style: .blocks, action: {
                args.push(ayuOtherPreferencesController(context: args.context))
            })
        case let .linksHeader(_, title):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: title, sectionId: self.section)
        case let .linkChannel(_, title):
            return ItemListDisclosureItem(presentationData: presentationData, title: title, label: "@AyuGram1337", sectionId: self.section, style: .blocks, action: {
                args.context.sharedContext.openExternalUrl(context: args.context, urlContext: .generic, url: "https://t.me/AyuGram1337", forceExternal: false, presentationData: args.context.sharedContext.currentPresentationData.with { $0 }, navigationController: nil, dismissInput: {})
            })
        case let .linkChat(_, title):
            return ItemListDisclosureItem(presentationData: presentationData, title: title, label: "@ayugramchat", sectionId: self.section, style: .blocks, action: {
                args.context.sharedContext.openExternalUrl(context: args.context, urlContext: .generic, url: "https://t.me/ayugramchat", forceExternal: false, presentationData: args.context.sharedContext.currentPresentationData.with { $0 }, navigationController: nil, dismissInput: {})
            })
        case let .linkDocs(_, title):
            return ItemListDisclosureItem(presentationData: presentationData, title: title, label: "docs.ayugram.one", sectionId: self.section, style: .blocks, action: {
                args.context.sharedContext.openExternalUrl(context: args.context, urlContext: .generic, url: "https://docs.ayugram.one", forceExternal: true, presentationData: args.context.sharedContext.currentPresentationData.with { $0 }, navigationController: nil, dismissInput: {})
            })
        }
    }
}

public func ayuPreferencesController(context: AccountContext) -> ViewController {
    var pushImpl: ((ViewController) -> Void)?
    var presentImpl: ((ViewController) -> Void)?

    let args = AyuMenuContextArguments(
        context: context,
        push: { vc in pushImpl?(vc) },
        present: { vc in presentImpl?(vc) }
    )

    let stateSignal = combineLatest(
        context.sharedContext.presentationData,
        AyuSettings.shared.signal
    )
    |> map { presentationData, settings -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        let ghostOn = AyuSettings.shared.isGhostModeActive(accountPeerId: context.account.peerId)
        let dbBytes = AyuDatabase.shared.databaseFileSizeBytes() + AyuAttachmentsManager.shared.totalUsedBytes()
        let sizeMB = String(format: "%.1f MB", Double(dbBytes) / 1048576.0)
        let filtersCount = AyuDatabase.shared.allFilters().count

        let entries: [AyuRootSafeEntry] = [
            .headerInfo(presentationData.theme, "AyuGram iOS v13.2\n" + AyuStrings.get("SettingsDescription", languageCode: lang)),
            .ghostQuickSwitch(presentationData.theme, AyuStrings.get("GhostModeToggle", languageCode: lang), ghostOn),
            .categoryGhost(presentationData.theme, AyuStrings.get("CategoryGhostMode", languageCode: lang), ghostOn ? "ON" : "OFF"),
            .categorySpy(presentationData.theme, AyuStrings.get("CategorySpy", languageCode: lang), sizeMB),
            .categoryFilters(presentationData.theme, AyuStrings.get("CategoryFilters", languageCode: lang), "\(filtersCount)"),
            .categoryGeneral(presentationData.theme, AyuStrings.get("CategoryGeneral", languageCode: lang)),
            .categoryAppearance(presentationData.theme, AyuStrings.get("CategoryAppearance", languageCode: lang), settings.appIcon),
            .categoryChats(presentationData.theme, AyuStrings.get("CategoryChats", languageCode: lang)),
            .categoryOther(presentationData.theme, AyuStrings.get("CategoryOther", languageCode: lang)),
            .linksHeader(presentationData.theme, AyuStrings.get("LinksHeader", languageCode: lang)),
            .linkChannel(presentationData.theme, AyuStrings.get("LinksChannel", languageCode: lang)),
            .linkChat(presentationData.theme, AyuStrings.get("LinksChats", languageCode: lang)),
            .linkDocs(presentationData.theme, AyuStrings.get("LinksDocumentation", languageCode: lang))
        ]

        let controllerState = ItemListControllerState(
            presentationData: ItemListPresentationData(presentationData),
            title: .text(AyuStrings.get("AyuPreferences", languageCode: lang)),
            leftNavigationButton: nil,
            rightNavigationButton: nil,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)
        )
        let listState = ItemListNodeState(
            presentationData: ItemListPresentationData(presentationData),
            entries: entries,
            style: .blocks
        )
        return (controllerState, (listState, args))
    }

    let controller = ItemListController(context: context, state: stateSignal)
    pushImpl = { [weak controller] vc in
        controller?.push(vc)
    }
    presentImpl = { [weak controller] vc in
        controller?.present(vc, in: .window(.root))
    }
    return controller
}

// MARK: - Generic Toggle / Picker Entry Infrastructure

private enum AyuSettingEntry: ItemListNodeEntry {
    case sectionHeader(Int, ItemListSectionId, PresentationTheme, String)
    case textFooter(Int, ItemListSectionId, PresentationTheme, String)
    case toggle(Int, ItemListSectionId, PresentationTheme, String, Bool, Bool, (Bool) -> Void)
    case disclosure(Int, ItemListSectionId, PresentationTheme, String, String, () -> Void)
    case action(Int, ItemListSectionId, PresentationTheme, String, ItemListActionKind, () -> Void)
    case input(Int, ItemListSectionId, PresentationTheme, String, String, (String) -> Void)

    var section: ItemListSectionId {
        switch self {
        case let .sectionHeader(_, s, _, _),
             let .textFooter(_, s, _, _),
             let .toggle(_, s, _, _, _, _, _),
             let .disclosure(_, s, _, _, _, _),
             let .action(_, s, _, _, _, _),
             let .input(_, s, _, _, _, _):
            return s
        }
    }

    var stableId: Int {
        switch self {
        case let .sectionHeader(id, _, _, _),
             let .textFooter(id, _, _, _),
             let .toggle(id, _, _, _, _, _, _),
             let .disclosure(id, _, _, _, _, _),
             let .action(id, _, _, _, _, _),
             let .input(id, _, _, _, _, _):
            return id
        }
    }

    static func ==(lhs: AyuSettingEntry, rhs: AyuSettingEntry) -> Bool {
        switch (lhs, rhs) {
        case let (.sectionHeader(li, ls, lt, ltxt), .sectionHeader(ri, rs, rt, rtxt)):
            return li == ri && ls == rs && lt === rt && ltxt == rtxt
        case let (.textFooter(li, ls, lt, ltxt), .textFooter(ri, rs, rt, rtxt)):
            return li == ri && ls == rs && lt === rt && ltxt == rtxt
        case let (.toggle(li, ls, lt, ltxt, lv, llock, _), .toggle(ri, rs, rt, rtxt, rv, rlock, _)):
            return li == ri && ls == rs && lt === rt && ltxt == rtxt && lv == rv && llock == rlock
        case let (.disclosure(li, ls, lt, ltxt, lval, _), .disclosure(ri, rs, rt, rtxt, rval, _)):
            return li == ri && ls == rs && lt === rt && ltxt == rtxt && lval == rval
        case let (.action(li, ls, lt, ltxt, lk, _), .action(ri, rs, rt, rtxt, rk, _)):
            return li == ri && ls == rs && lt === rt && ltxt == rtxt && lk == rk
        case let (.input(li, ls, lt, lp, lval, _), .input(ri, rs, rt, rp, rval, _)):
            return li == ri && ls == rs && lt === rt && lp == rp && lval == rval
        default:
            return false
        }
    }

    static func <(lhs: AyuSettingEntry, rhs: AyuSettingEntry) -> Bool {
        if lhs.section != rhs.section {
            return lhs.section < rhs.section
        }
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        switch self {
        case let .sectionHeader(_, s, _, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: s)
        case let .textFooter(_, s, _, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: s)
        case let .toggle(_, s, _, title, value, locked, updated):
            return ItemListSwitchItem(
                presentationData: presentationData,
                title: title + (locked ? " 🔒" : ""),
                value: value,
                sectionId: s,
                style: .blocks,
                updated: updated
            )
        case let .disclosure(_, s, _, title, label, action):
            return ItemListDisclosureItem(
                presentationData: presentationData,
                title: title,
                label: label,
                sectionId: s,
                style: .blocks,
                action: action
            )
        case let .action(_, s, _, title, kind, action):
            return ItemListActionItem(
                presentationData: presentationData,
                title: title,
                kind: kind,
                alignment: .natural,
                sectionId: s,
                style: .blocks,
                action: action
            )
        case let .input(_, s, _, placeholder, value, updated):
            return ItemListSingleLineInputItem(
                presentationData: presentationData,
                title: NSAttributedString(),
                text: value,
                placeholder: placeholder,
                clearType: .always,
                sectionId: s,
                textUpdated: updated,
                action: {}
            )
        }
    }
}

private func makeSimpleSettingsController(
    context: AccountContext,
    titleKey: String,
    rightButton: ItemListNavigationButton? = nil,
    buildEntries: @escaping (PresentationData, AyuSettingsData, _ push: @escaping (ViewController) -> Void, _ present: @escaping (ViewController) -> Void, ViewController?) -> [AyuSettingEntry]
) -> ViewController {
    var pushImpl: ((ViewController) -> Void)?
    var presentImpl: ((ViewController) -> Void)?
    weak var controllerRef: ViewController?

    let stateSignal = combineLatest(
        context.sharedContext.presentationData,
        AyuSettings.shared.signal,
        ayuInitialTriggerSignal(AyuDatabase.shared.changes)
    )
    |> map { presentationData, settings, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        let entries = buildEntries(
            presentationData,
            settings,
            { vc in pushImpl?(vc) },
            { vc in presentImpl?(vc) },
            controllerRef
        )
        let controllerState = ItemListControllerState(
            presentationData: ItemListPresentationData(presentationData),
            title: .text(AyuStrings.get(titleKey, languageCode: lang)),
            leftNavigationButton: nil,
            rightNavigationButton: rightButton,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)
        )
        let listState = ItemListNodeState(
            presentationData: ItemListPresentationData(presentationData),
            entries: entries,
            style: .blocks
        )
        return (controllerState, (listState, ()))
    }

    let controller = ItemListController(context: context, state: stateSignal)
    controllerRef = controller
    pushImpl = { [weak controller] vc in
        controller?.push(vc)
    }
    presentImpl = { [weak controller] vc in
        controller?.present(vc, in: .window(.root))
    }
    return controller
}

// MARK: - 1. Ghost Mode Preferences

public func ayuGhostPreferencesController(context: AccountContext) -> ViewController {
    return makeSimpleSettingsController(context: context, titleKey: "CategoryGhostMode") { presentationData, settings, _, present, _ in
        let lang = presentationData.strings.baseLanguageCode
        let theme = presentationData.theme
        let peerId = context.account.peerId
        let ghost = AyuSettings.shared.ghostSettings(for: peerId)
        let active = ghost.isGhostModeActive

        var list: [AyuSettingEntry] = []
        // Section 0: Scope & Master Toggle
        list.append(.sectionHeader(1, 0, theme, AyuStrings.get("GhostModeScopeHeader", languageCode: lang)))
        list.append(.toggle(2, 0, theme, AyuStrings.get("GhostModeGlobal", languageCode: lang), settings.useGlobalGhostMode, false) { v in
            AyuSettings.shared.update { $0.useGlobalGhostMode = v }
        })
        list.append(.toggle(3, 0, theme, AyuStrings.get("GhostModeToggle", languageCode: lang), active, false) { v in
            AyuSettings.shared.setGhostModeEnabled(v, accountPeerId: peerId)
            if v && AyuSettings.shared.ghostSettings(for: peerId).sendOfflinePacketAfterOnline {
                AyuGhostManager.shared.sendOfflineNow(network: context.account.network)
            }
        })

        // Section 1: Ghost Essentials
        list.append(.sectionHeader(10, 1, theme, AyuStrings.get("GhostEssentialsHeader", languageCode: lang)))
        list.append(.toggle(11, 1, theme, AyuStrings.get("DontReadMessages", languageCode: lang), !ghost.sendReadMessages, ghost.sendReadMessagesLocked) { v in
            AyuSettings.shared.updateGhostSettings(for: peerId) { $0.sendReadMessages = !v }
        })
        list.append(.toggle(12, 1, theme, AyuStrings.get("DontReadStories", languageCode: lang), !ghost.sendReadStories, ghost.sendReadStoriesLocked) { v in
            AyuSettings.shared.updateGhostSettings(for: peerId) { $0.sendReadStories = !v }
        })
        list.append(.toggle(13, 1, theme, AyuStrings.get("DontSendOnline", languageCode: lang), !ghost.sendOnlinePackets, ghost.sendOnlinePacketsLocked) { v in
            AyuSettings.shared.updateGhostSettings(for: peerId) { $0.sendOnlinePackets = !v }
            if v { AyuGhostManager.shared.sendOfflineNow(network: context.account.network) }
        })
        list.append(.toggle(14, 1, theme, AyuStrings.get("DontSendTyping", languageCode: lang), !ghost.sendUploadProgress, ghost.sendUploadProgressLocked) { v in
            AyuSettings.shared.updateGhostSettings(for: peerId) { $0.sendUploadProgress = !v }
        })
        list.append(.toggle(15, 1, theme, AyuStrings.get("GoOfflineAutomatically", languageCode: lang), ghost.sendOfflinePacketAfterOnline, ghost.sendOfflinePacketAfterOnlineLocked) { v in
            AyuSettings.shared.updateGhostSettings(for: peerId) { $0.sendOfflinePacketAfterOnline = v }
        })
        list.append(.disclosure(16, 1, theme, "Lock Ghost Toggles", "", {
            let sheet = ActionSheetController(presentationData: presentationData)
            let items: [ActionSheetItem] = [
                ActionSheetButtonItem(title: "\(AyuStrings.get("DontReadMessages", languageCode: lang)) \(ghost.sendReadMessagesLocked ? "🔒" : "")", color: .accent, action: { [weak sheet] in
                    sheet?.dismissAnimated()
                    AyuSettings.shared.updateGhostSettings(for: peerId) { $0.sendReadMessagesLocked.toggle() }
                }),
                ActionSheetButtonItem(title: "\(AyuStrings.get("DontReadStories", languageCode: lang)) \(ghost.sendReadStoriesLocked ? "🔒" : "")", color: .accent, action: { [weak sheet] in
                    sheet?.dismissAnimated()
                    AyuSettings.shared.updateGhostSettings(for: peerId) { $0.sendReadStoriesLocked.toggle() }
                }),
                ActionSheetButtonItem(title: "\(AyuStrings.get("DontSendOnline", languageCode: lang)) \(ghost.sendOnlinePacketsLocked ? "🔒" : "")", color: .accent, action: { [weak sheet] in
                    sheet?.dismissAnimated()
                    AyuSettings.shared.updateGhostSettings(for: peerId) { $0.sendOnlinePacketsLocked.toggle() }
                }),
                ActionSheetButtonItem(title: "\(AyuStrings.get("DontSendTyping", languageCode: lang)) \(ghost.sendUploadProgressLocked ? "🔒" : "")", color: .accent, action: { [weak sheet] in
                    sheet?.dismissAnimated()
                    AyuSettings.shared.updateGhostSettings(for: peerId) { $0.sendUploadProgressLocked.toggle() }
                }),
                ActionSheetButtonItem(title: "\(AyuStrings.get("GoOfflineAutomatically", languageCode: lang)) \(ghost.sendOfflinePacketAfterOnlineLocked ? "🔒" : "")", color: .accent, action: { [weak sheet] in
                    sheet?.dismissAnimated()
                    AyuSettings.shared.updateGhostSettings(for: peerId) { $0.sendOfflinePacketAfterOnlineLocked.toggle() }
                })
            ]
            sheet.setItemGroups([
                ActionSheetItemGroup(items: items),
                ActionSheetItemGroup(items: [ActionSheetButtonItem(title: AyuStrings.get("Cancel", languageCode: lang), color: .accent, font: .bold, action: { [weak sheet] in sheet?.dismissAnimated() })])
            ])
            present(sheet)
        }))
        list.append(.textFooter(17, 1, theme, AyuStrings.get("GhostLockHint", languageCode: lang)))

        // Section 2: Mark Read After Actions
        list.append(.toggle(20, 2, theme, AyuStrings.get("MarkReadAfterSend", languageCode: lang), ghost.markReadAfterSend, false) { v in
            AyuSettings.shared.updateGhostSettings(for: peerId) { $0.markReadAfterSend = v }
        })
        list.append(.toggle(21, 2, theme, AyuStrings.get("MarkReadAfterReaction", languageCode: lang), ghost.markReadAfterReaction, false) { v in
            AyuSettings.shared.updateGhostSettings(for: peerId) { $0.markReadAfterReaction = v }
        })
        list.append(.toggle(22, 2, theme, AyuStrings.get("MarkReadAfterPoll", languageCode: lang), ghost.markReadAfterPoll, false) { v in
            AyuSettings.shared.updateGhostSettings(for: peerId) { $0.markReadAfterPoll = v }
        })
        list.append(.textFooter(23, 2, theme, AyuStrings.get("MarkReadAfterActionDescription", languageCode: lang)))

        // Section 3: Advanced Ghost Behavior
        list.append(.toggle(30, 3, theme, AyuStrings.get("UseScheduledMessages", languageCode: lang), ghost.useScheduledMessages, false) { v in
            AyuSettings.shared.updateGhostSettings(for: peerId) { $0.useScheduledMessages = v }
        })
        let soundLabel: String
        switch ghost.sendWithoutSound {
        case .never: soundLabel = AyuStrings.get("SendWithoutSoundNever", languageCode: lang)
        case .inGhostMode: soundLabel = AyuStrings.get("SendWithoutSoundInGhostMode", languageCode: lang)
        case .always: soundLabel = AyuStrings.get("SendWithoutSoundAlways", languageCode: lang)
        }
        list.append(.disclosure(31, 3, theme, AyuStrings.get("SendWithoutSound", languageCode: lang), soundLabel, {
            let sheet = ActionSheetController(presentationData: presentationData)
            let options: [(AyuSendWithoutSoundOption, String)] = [
                (.never, AyuStrings.get("SendWithoutSoundNever", languageCode: lang)),
                (.inGhostMode, AyuStrings.get("SendWithoutSoundInGhostMode", languageCode: lang)),
                (.always, AyuStrings.get("SendWithoutSoundAlways", languageCode: lang))
            ]
            sheet.setItemGroups([
                ActionSheetItemGroup(items: options.map { opt, label in
                    ActionSheetButtonItem(title: label, color: .accent, action: { [weak sheet] in
                        sheet?.dismissAnimated()
                        AyuSettings.shared.updateGhostSettings(for: peerId) { $0.sendWithoutSound = opt }
                    })
                }),
                ActionSheetItemGroup(items: [ActionSheetButtonItem(title: AyuStrings.get("Cancel", languageCode: lang), color: .accent, font: .bold, action: { [weak sheet] in sheet?.dismissAnimated() })])
            ])
            present(sheet)
        }))
        list.append(.toggle(32, 3, theme, AyuStrings.get("SuggestGhostStoryAlert", languageCode: lang), ghost.suggestGhostModeBeforeViewingStory, false) { v in
            AyuSettings.shared.updateGhostSettings(for: peerId) { $0.suggestGhostModeBeforeViewingStory = v }
        })
        list.append(.toggle(33, 3, theme, AyuStrings.get("DisplayGhostStatus", languageCode: lang), settings.displayGhostStatus, false) { v in
            AyuSettings.shared.update { $0.displayGhostStatus = v }
        })
        list.append(.textFooter(34, 3, theme, AyuStrings.get("UseScheduledMessagesDescription", languageCode: lang)))

        return list
    }
}

// MARK: - 2. Message Saving (Anti-Recall / Spy) Preferences

public func ayuSpyPreferencesController(context: AccountContext) -> ViewController {
    return makeSimpleSettingsController(context: context, titleKey: "CategorySpy") { presentationData, settings, push, present, controllerRef in
        let lang = presentationData.strings.baseLanguageCode
        let theme = presentationData.theme
        let attachBytes = AyuAttachmentsManager.shared.totalUsedBytes()
        let attachStr = String(format: "%.1f MB", Double(attachBytes) / 1048576.0)
        let dbStr = String(format: "%.1f MB", Double(AyuDatabase.shared.databaseFileSizeBytes()) / 1048576.0)

        var list: [AyuSettingEntry] = []
        list.append(.sectionHeader(1, 0, theme, AyuStrings.get("SpyEssentialsHeader", languageCode: lang)))
        list.append(.toggle(2, 0, theme, AyuStrings.get("SaveDeletedMessages", languageCode: lang), settings.saveDeletedMessages, false) { v in
            AyuSettings.shared.update { $0.saveDeletedMessages = v }
        })
        list.append(.toggle(3, 0, theme, AyuStrings.get("SaveMessagesHistory", languageCode: lang), settings.saveMessagesHistory, false) { v in
            AyuSettings.shared.update { $0.saveMessagesHistory = v }
        })
        list.append(.toggle(4, 0, theme, AyuStrings.get("SaveAttachments", languageCode: lang), settings.saveAttachments, false) { v in
            AyuSettings.shared.update { $0.saveAttachments = v }
        })
        let limitStr = settings.saveAttachmentsMaxSizeMB >= 102400 ? "Unlimited" : "\(settings.saveAttachmentsMaxSizeMB) MB"
        list.append(.disclosure(5, 0, theme, AyuStrings.get("SaveAttachmentsMaxSize", languageCode: lang), "\(attachStr) / \(limitStr)", {
            let sheet = ActionSheetController(presentationData: presentationData)
            let sizes: [(Int, String)] = [(128, "128 MB"), (512, "512 MB"), (1024, "1 GB"), (2048, "2 GB"), (5120, "5 GB"), (102400, "Unlimited")]
            sheet.setItemGroups([
                ActionSheetItemGroup(items: sizes.map { val, title in
                    ActionSheetButtonItem(title: title, color: .accent, action: { [weak sheet] in
                        sheet?.dismissAnimated()
                        AyuSettings.shared.update { $0.saveAttachmentsMaxSizeMB = val }
                        AyuAttachmentsManager.shared.enforceSizeLimit()
                    })
                }),
                ActionSheetItemGroup(items: [ActionSheetButtonItem(title: AyuStrings.get("Cancel", languageCode: lang), color: .accent, font: .bold, action: { [weak sheet] in sheet?.dismissAnimated() })])
            ])
            present(sheet)
        }))
        list.append(.toggle(6, 0, theme, AyuStrings.get("SaveForBots", languageCode: lang), settings.saveForBots, false) { v in
            AyuSettings.shared.update { $0.saveForBots = v }
        })

        // Scopes
        list.append(.toggle(10, 1, theme, AyuStrings.get("SaveInPrivateChats", languageCode: lang), settings.saveInPrivateChats, false) { v in
            AyuSettings.shared.update { $0.saveInPrivateChats = v }
        })
        list.append(.toggle(11, 1, theme, AyuStrings.get("SaveInPublicGroups", languageCode: lang), settings.saveInPublicGroups, false) { v in
            AyuSettings.shared.update { $0.saveInPublicGroups = v }
        })
        list.append(.toggle(12, 1, theme, AyuStrings.get("SaveInPrivateGroups", languageCode: lang), settings.saveInPrivateGroups, false) { v in
            AyuSettings.shared.update { $0.saveInPrivateGroups = v }
        })
        list.append(.toggle(13, 1, theme, AyuStrings.get("SaveInPublicChannels", languageCode: lang), settings.saveInPublicChannels, false) { v in
            AyuSettings.shared.update { $0.saveInPublicChannels = v }
        })
        list.append(.toggle(14, 1, theme, AyuStrings.get("SaveInPrivateChannels", languageCode: lang), settings.saveInPrivateChannels, false) { v in
            AyuSettings.shared.update { $0.saveInPrivateChannels = v }
        })

        // Spy extra + DB
        list.append(.toggle(20, 2, theme, AyuStrings.get("SpySaveReadMarks", languageCode: lang), settings.saveReadMarks, false) { v in
            AyuSettings.shared.update { $0.saveReadMarks = v }
        })
        list.append(.toggle(21, 2, theme, AyuStrings.get("SpySaveLocalOnline", languageCode: lang), settings.saveLocalOnline, false) { v in
            AyuSettings.shared.update { $0.saveLocalOnline = v }
        })
        list.append(.toggle(22, 2, theme, AyuStrings.get("WALMode", languageCode: lang), settings.walMode, false) { v in
            AyuSettings.shared.update { $0.walMode = v }
            AyuDatabase.shared.setWALEnabled(v)
        })

        list.append(.disclosure(30, 3, theme, AyuStrings.get("ViewDeleted", languageCode: lang), dbStr, {
            push(ayuAllDeletedDialogsController(context: context))
        }))
        list.append(.action(31, 3, theme, AyuStrings.get("ExportDatabase", languageCode: lang), .generic, {
            if let data = AyuDatabase.shared.exportBundleData() {
                let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("ayugram_backup.json")
                try? data.write(to: url)
                let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                context.sharedContext.applicationBindings.presentNativeController(activity)
            }
        }))
        list.append(.action(32, 3, theme, AyuStrings.get("ImportDatabase", languageCode: lang), .generic, {
            if let text = UIPasteboard.general.string, let data = text.data(using: .utf8) {
                let count = AyuDatabase.shared.importBundleData(data, replaceExisting: false)
                ayuPresentToast(on: controllerRef, text: "Imported \(count) records", context: context)
            }
        }))
        list.append(.action(33, 3, theme, AyuStrings.get("ClearDatabase", languageCode: lang), .destructive, {
            let alert = textAlertController(
                context: context,
                title: AyuStrings.get("ClearDatabase", languageCode: lang),
                text: AyuStrings.get("ResetSettingsConfirm", languageCode: lang),
                actions: [
                    TextAlertAction(type: .genericAction, title: AyuStrings.get("Cancel", languageCode: lang), action: {}),
                    TextAlertAction(type: .destructiveAction, title: AyuStrings.get("ClearDatabase", languageCode: lang), action: {
                        AyuDatabase.shared.clearAllMessages()
                        AyuAttachmentsManager.shared.clearAllAttachments()
                        ayuPresentToast(on: controllerRef, text: AyuStrings.get("DatabaseCleared", languageCode: lang), context: context)
                    })
                ]
            )
            present(alert)
        }))
        let ru = AyuStrings.isRussian(lang)
        list.append(.sectionHeader(40, 4, theme, ru ? "Уведомления и события" : "Alerts and events"))
        list.append(.action(41, 4, theme, ru ? "Проверить уведомления" : "Test notifications", .generic, {
            AyuAlerts.check(ru: ru) { report in
                present(textAlertController(context: context, title: "AyuGram", text: report, actions: [
                    TextAlertAction(type: .genericAction, title: "OK", action: {})
                ]))
            }
        }))
        list.append(.toggle(42, 4, theme, ru ? "Резервные уведомления" : "Local fallback alerts", settings.localAlertFallback ?? true, false) { value in
            AyuSettings.shared.update { $0.localAlertFallback = value }
        })
        list.append(.toggle(43, 4, theme, ru ? "Сигналы о скриншотах" : "Screenshot alerts", settings.screenshotAlerts ?? true, false) { value in
            AyuSettings.shared.update { $0.screenshotAlerts = value }
        })
        list.append(.textFooter(44, 4, theme, ru
            ? "Резервные уведомления работают, пока iOS позволяет AyuGram получать сообщения. Если push работает и появляются дубли, отключите резерв. Скриншоты видны, только когда Telegram прислал событие. Для отслеживания счётчика удерживайте пост канала и выберите «Следить за пересылками»."
            : "Local alerts work while iOS lets AyuGram receive messages. Disable them if push produces duplicates. Screenshots require an event from Telegram. Long-press a channel post to watch its forward count."))
        return list
    }
}

// MARK: - 3. Filters Preferences

public func ayuFiltersPreferencesController(context: AccountContext) -> ViewController {
    return makeSimpleSettingsController(context: context, titleKey: "CategoryFilters") { presentationData, settings, push, present, controllerRef in
        let lang = presentationData.strings.baseLanguageCode
        let theme = presentationData.theme
        let sharedFilters = AyuDatabase.shared.sharedFilters()

        var list: [AyuSettingEntry] = []
        list.append(.toggle(1, 0, theme, AyuStrings.get("RegexFiltersEnable", languageCode: lang), settings.filtersEnabled, false) { v in
            AyuSettings.shared.update { $0.filtersEnabled = v }
        })
        list.append(.toggle(2, 0, theme, AyuStrings.get("RegexFiltersEnableSharedInChats", languageCode: lang), settings.filtersEnabledInChats, false) { v in
            AyuSettings.shared.update { $0.filtersEnabledInChats = v }
        })
        list.append(.toggle(3, 0, theme, AyuStrings.get("FiltersHideFromBlocked", languageCode: lang), settings.hideFromBlocked, false) { v in
            AyuSettings.shared.update { $0.hideFromBlocked = v }
        })
        list.append(.toggle(4, 0, theme, AyuStrings.get("FilterZalgo", languageCode: lang), settings.filterZalgo, false) { v in
            AyuSettings.shared.update { $0.filterZalgo = v }
        })

        // Shared filters section
        list.append(.sectionHeader(10, 1, theme, AyuStrings.get("RegexFiltersShared", languageCode: lang)))
        list.append(.action(11, 1, theme, AyuStrings.get("RegexFiltersAdd", languageCode: lang), .generic, {
            push(ayuQuickFilterController(context: context, peerId: nil, initialPattern: nil))
        }))
        for (idx, filter) in sharedFilters.enumerated() {
            let badge = (filter.reversed ? "[REV] " : "") + (filter.caseInsensitive ? "[i] " : "")
            list.append(.disclosure(100 + idx, 1, theme, "\(badge)\(filter.text)", filter.enabled ? "ON" : "OFF", {
                let sheet = ActionSheetController(presentationData: presentationData)
                sheet.setItemGroups([
                    ActionSheetItemGroup(items: [
                        ActionSheetButtonItem(title: filter.enabled ? "Disable" : "Enable", color: .accent, action: { [weak sheet] in
                            sheet?.dismissAnimated()
                            var updated = filter
                            updated.enabled.toggle()
                            AyuDatabase.shared.upsertFilter(updated)
                            AyuFiltersManager.shared.rebuildCache()
                        }),
                        ActionSheetButtonItem(title: presentationData.strings.Common_Delete, color: .destructive, action: { [weak sheet] in
                            sheet?.dismissAnimated()
                            AyuDatabase.shared.deleteFilter(id: filter.id)
                            AyuFiltersManager.shared.rebuildCache()
                        })
                    ]),
                    ActionSheetItemGroup(items: [ActionSheetButtonItem(title: AyuStrings.get("Cancel", languageCode: lang), color: .accent, font: .bold, action: { [weak sheet] in sheet?.dismissAnimated() })])
                ])
                present(sheet)
            }))
        }

        // Import/Export/Shadow Ban section
        list.append(.sectionHeader(500, 2, theme, AyuStrings.get("FiltersShadowBan", languageCode: lang) + " (\(settings.shadowBanIds.count))"))
        for (idx, uid) in settings.shadowBanIds.enumerated() {
            list.append(.action(501 + idx, 2, theme, "Remove Shadow Ban: \(uid)", .destructive, {
                AyuSettings.shared.removeShadowBan(uid)
            }))
        }
        list.append(.action(800, 3, theme, AyuStrings.get("FiltersExport", languageCode: lang), .generic, {
            UIPasteboard.general.string = AyuFiltersManager.shared.exportFiltersJSON()
            ayuPresentToast(on: controllerRef, text: "Filters JSON copied", context: context)
        }))
        list.append(.action(801, 3, theme, AyuStrings.get("FiltersImport", languageCode: lang), .generic, {
            if let str = UIPasteboard.general.string {
                let count = AyuFiltersManager.shared.importFiltersJSON(str)
                ayuPresentToast(on: controllerRef, text: "Imported \(count) filters", context: context)
            }
        }))
        list.append(.action(802, 3, theme, AyuStrings.get("FiltersClear", languageCode: lang), .destructive, {
            AyuDatabase.shared.deleteAllFilters()
            AyuFiltersManager.shared.rebuildCache()
        }))
        return list
    }
}

// MARK: - 4. General Preferences

public func ayuGeneralPreferencesController(context: AccountContext) -> ViewController {
    return makeSimpleSettingsController(context: context, titleKey: "CategoryGeneral") { presentationData, settings, _, present, _ in
        let lang = presentationData.strings.baseLanguageCode
        let theme = presentationData.theme

        var list: [AyuSettingEntry] = []
        let providerLabel: String
        switch settings.translationProvider {
        case .telegram: providerLabel = "Telegram"
        case .google: providerLabel = "Google"
        case .yandex: providerLabel = "Yandex"
        case .native: providerLabel = "iOS"
        }
        list.append(.disclosure(1, 0, theme, AyuStrings.get("TranslationProvider", languageCode: lang), providerLabel, {
            let sheet = ActionSheetController(presentationData: presentationData)
            let options: [(AyuTranslationProvider, String)] = [(.telegram, "Telegram"), (.google, "Google"), (.yandex, "Yandex"), (.native, "iOS")]
            sheet.setItemGroups([
                ActionSheetItemGroup(items: options.map { val, label in
                    ActionSheetButtonItem(title: label, color: .accent, action: { [weak sheet] in
                        sheet?.dismissAnimated()
                        AyuSettings.shared.update { $0.translationProvider = val }
                    })
                }),
                ActionSheetItemGroup(items: [ActionSheetButtonItem(title: AyuStrings.get("Cancel", languageCode: lang), color: .accent, font: .bold, action: { [weak sheet] in sheet?.dismissAnimated() })])
            ])
            present(sheet)
        }))
        list.append(.toggle(2, 0, theme, AyuStrings.get("LocalPremium", languageCode: lang), settings.localPremium, false) { v in
            AyuSettings.shared.update { $0.localPremium = v }
        })
        list.append(.textFooter(3, 0, theme, AyuStrings.get("LocalPremiumNotice", languageCode: lang)))

        list.append(.toggle(10, 1, theme, AyuStrings.get("DisableAds", languageCode: lang), settings.disableAds, false) { v in
            AyuSettings.shared.update { $0.disableAds = v }
        })
        list.append(.toggle(11, 1, theme, AyuStrings.get("DisableStories", languageCode: lang), settings.disableStories, false) { v in
            AyuSettings.shared.update { $0.disableStories = v }
        })
        list.append(.toggle(12, 1, theme, AyuStrings.get("DisableOpenLinkWarning", languageCode: lang), settings.disableOpenLinkWarning, false) { v in
            AyuSettings.shared.update { $0.disableOpenLinkWarning = v }
        })
        list.append(.toggle(13, 1, theme, AyuStrings.get("CollapseSimilarChannels", languageCode: lang), settings.collapseSimilarChannels, false) { v in
            AyuSettings.shared.update { $0.collapseSimilarChannels = v }
        })
        list.append(.toggle(14, 1, theme, AyuStrings.get("HideSimilarChannels", languageCode: lang), settings.hideSimilarChannels, false) { v in
            AyuSettings.shared.update { $0.hideSimilarChannels = v }
        })
        list.append(.toggle(15, 1, theme, AyuStrings.get("DisableNotifyDelay", languageCode: lang), settings.disableNotificationsDelay, false) { v in
            AyuSettings.shared.update { $0.disableNotificationsDelay = v }
        })
        list.append(.toggle(16, 1, theme, AyuStrings.get("ImproveLinkPreviews", languageCode: lang), settings.improveLinkPreviews, false) { v in
            AyuSettings.shared.update { $0.improveLinkPreviews = v }
        })
        list.append(.toggle(17, 1, theme, AyuStrings.get("ShowMessageSeconds", languageCode: lang), settings.showMessageSeconds, false) { v in
            AyuSettings.shared.update { $0.showMessageSeconds = v }
        })
        let peerIdLabel: String
        switch settings.showPeerId {
        case .hidden: peerIdLabel = AyuStrings.get("ShowPeerIdHide", languageCode: lang)
        case .telegramApi: peerIdLabel = "Telegram API"
        case .botApi: peerIdLabel = "Bot API"
        }
        list.append(.disclosure(18, 1, theme, AyuStrings.get("ShowPeerId", languageCode: lang), peerIdLabel, {
            let sheet = ActionSheetController(presentationData: presentationData)
            let options: [(AyuPeerIdDisplay, String)] = [
                (.hidden, AyuStrings.get("ShowPeerIdHide", languageCode: lang)),
                (.telegramApi, "Telegram API"),
                (.botApi, "Bot API")
            ]
            sheet.setItemGroups([
                ActionSheetItemGroup(items: options.map { val, label in
                    ActionSheetButtonItem(title: label, color: .accent, action: { [weak sheet] in
                        sheet?.dismissAnimated()
                        AyuSettings.shared.update { $0.showPeerId = val }
                    })
                }),
                ActionSheetItemGroup(items: [ActionSheetButtonItem(title: AyuStrings.get("Cancel", languageCode: lang), color: .accent, font: .bold, action: { [weak sheet] in sheet?.dismissAnimated() })])
            ])
            present(sheet)
        }))
        list.append(.toggle(19, 1, theme, AyuStrings.get("AyuForward", languageCode: lang), settings.ayuForwardEnabled, false) { v in
            AyuSettings.shared.update { $0.ayuForwardEnabled = v }
        })
        list.append(.toggle(20, 1, theme, AyuStrings.get("KeepSecretChatMedia", languageCode: lang), settings.keepSecretChatMedia, false) { v in
            AyuSettings.shared.update { $0.keepSecretChatMedia = v }
        })

        // Send Confirmations
        list.append(.sectionHeader(30, 2, theme, AyuStrings.get("ConfirmationsTitle", languageCode: lang)))
        list.append(.toggle(31, 2, theme, AyuStrings.get("StickerConfirmation", languageCode: lang), settings.stickerConfirmation, false) { v in
            AyuSettings.shared.update { $0.stickerConfirmation = v }
        })
        list.append(.toggle(32, 2, theme, AyuStrings.get("GIFConfirmation", languageCode: lang), settings.gifConfirmation, false) { v in
            AyuSettings.shared.update { $0.gifConfirmation = v }
        })
        list.append(.toggle(33, 2, theme, AyuStrings.get("VoiceConfirmation", languageCode: lang), settings.voiceConfirmation, false) { v in
            AyuSettings.shared.update { $0.voiceConfirmation = v }
        })
        list.append(.toggle(34, 2, theme, AyuStrings.get("RoundConfirmation", languageCode: lang), settings.roundConfirmation, false) { v in
            AyuSettings.shared.update { $0.roundConfirmation = v }
        })

        // Spamblock Helper
        list.append(.action(40, 3, theme, AyuStrings.get("CheckSpamblock", languageCode: lang), .generic, {
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            context.sharedContext.openExternalUrl(context: context, urlContext: .generic, url: "https://t.me/SpamBot", forceExternal: false, presentationData: presentationData, navigationController: nil, dismissInput: {})
        }))
        list.append(.textFooter(41, 3, theme, AyuStrings.get("SpamblockNotice", languageCode: lang)))
        return list
    }
}

// MARK: - 5. Appearance Preferences

public func ayuAppearancePreferencesController(context: AccountContext) -> ViewController {
    return makeSimpleSettingsController(context: context, titleKey: "CategoryAppearance") { presentationData, settings, _, present, controllerRef in
        let lang = presentationData.strings.baseLanguageCode
        let theme = presentationData.theme

        var list: [AyuSettingEntry] = []
        list.append(.disclosure(1, 0, theme, AyuStrings.get("AppIconHeader", languageCode: lang), settings.appIcon, {
            let icons: [(key: String?, title: String)] = [
                (nil, "AyuGram Default"),
                ("AyuAlt", "AyuGram Alt"),
                ("AyuTyan", "AyuTyan (Chibi)"),
                ("AyuChibi2", "AyuTyan 2"),
                ("AyuExtera", "exteraGram"),
                ("AyuExtera2", "exteraGram 2"),
                ("AyuDiscord", "Discord"),
                ("AyuSpotify", "Spotify"),
                ("AyuNothing", "Nothing"),
                ("AyuWin95", "Windows 95"),
                ("AyuYaPlus", "YaPlus"),
                ("AyuBard", "Bard")
            ]
            let sheet = ActionSheetController(presentationData: presentationData)
            sheet.setItemGroups([
                ActionSheetItemGroup(items: icons.map { key, title in
                    ActionSheetButtonItem(title: title, color: .accent, action: { [weak sheet] in
                        sheet?.dismissAnimated()
                        AyuSettings.shared.update { $0.appIcon = key ?? "AyuDefault" }
                        context.sharedContext.applicationBindings.requestSetAlternateIconName(key) { ok in
                            if !ok {
                                ayuPresentToast(on: controllerRef, text: "Icon registered for signed app bundle", context: context)
                            }
                        }
                    })
                }),
                ActionSheetItemGroup(items: [ActionSheetButtonItem(title: AyuStrings.get("Cancel", languageCode: lang), color: .accent, font: .bold, action: { [weak sheet] in sheet?.dismissAnimated() })])
            ])
            present(sheet)
        }))

        let cornerLabel: String
        if settings.avatarCorners >= AyuSettingsData.maxAvatarCorners {
            cornerLabel = AyuStrings.get("AvatarCornersCircle", languageCode: lang)
        } else if settings.avatarCorners == 0 {
            cornerLabel = AyuStrings.get("AvatarCornersSquare", languageCode: lang)
        } else {
            cornerLabel = "\(settings.avatarCorners)pt"
        }
        list.append(.disclosure(2, 0, theme, AyuStrings.get("AvatarCorners", languageCode: lang), cornerLabel, {
            let sheet = ActionSheetController(presentationData: presentationData)
            let presets: [(Int, String)] = [
                (0, AyuStrings.get("AvatarCornersSquare", languageCode: lang) + " (0pt)"),
                (6, "6pt"),
                (10, "10pt"),
                (14, "14pt"),
                (18, "18pt"),
                (23, AyuStrings.get("AvatarCornersCircle", languageCode: lang))
            ]
            sheet.setItemGroups([
                ActionSheetItemGroup(items: presets.map { val, title in
                    ActionSheetButtonItem(title: title, color: .accent, action: { [weak sheet] in
                        sheet?.dismissAnimated()
                        AyuSettings.shared.update { $0.avatarCorners = val }
                    })
                }),
                ActionSheetItemGroup(items: [ActionSheetButtonItem(title: AyuStrings.get("Cancel", languageCode: lang), color: .accent, font: .bold, action: { [weak sheet] in sheet?.dismissAnimated() })])
            ])
            present(sheet)
        }))
        list.append(.toggle(3, 0, theme, AyuStrings.get("SingleCornerRadius", languageCode: lang), settings.singleCornerRadius, false) { v in
            AyuSettings.shared.update { $0.singleCornerRadius = v }
        })
        list.append(.toggle(4, 0, theme, AyuStrings.get("DisableCustomBackgrounds", languageCode: lang), settings.disableCustomBackgrounds, false) { v in
            AyuSettings.shared.update { $0.disableCustomBackgrounds = v }
        })
        list.append(.toggle(5, 0, theme, AyuStrings.get("HidePremiumStatuses", languageCode: lang), settings.hidePremiumStatuses, false) { v in
            AyuSettings.shared.update { $0.hidePremiumStatuses = v }
        })
        list.append(.toggle(6, 0, theme, AyuStrings.get("HideNotificationCounters", languageCode: lang), settings.hideNotificationCounters, false) { v in
            AyuSettings.shared.update { $0.hideNotificationCounters = v }
        })
        list.append(.toggle(7, 0, theme, AyuStrings.get("HideAllChats", languageCode: lang), settings.hideAllChatsFolder, false) { v in
            AyuSettings.shared.update { $0.hideAllChatsFolder = v }
        })

        list.append(.toggle(20, 1, theme, AyuStrings.get("StreamerMode", languageCode: lang), settings.streamerMode, false) { v in
            AyuSettings.shared.update { $0.streamerMode = v }
            AyuStreamerModeManager.shared.updateOverlay()
        })
        list.append(.textFooter(21, 1, theme, AyuStrings.get("StreamerModeDescription", languageCode: lang)))
        return list
    }
}

// MARK: - 6. Chats & Message Rendering Preferences

public func ayuChatsPreferencesController(context: AccountContext) -> ViewController {
    return makeSimpleSettingsController(context: context, titleKey: "CategoryChats") { presentationData, settings, _, present, _ in
        let lang = presentationData.strings.baseLanguageCode
        let theme = presentationData.theme

        var list: [AyuSettingEntry] = []
        list.append(.disclosure(1, 0, theme, AyuStrings.get("MessageBubbleRadius", languageCode: lang), "\(settings.messageBubbleRadius)pt", {
            let sheet = ActionSheetController(presentationData: presentationData)
            let radii = [4, 8, 12, 17, 20]
            sheet.setItemGroups([
                ActionSheetItemGroup(items: radii.map { r in
                    ActionSheetButtonItem(title: "\(r)pt", color: .accent, action: { [weak sheet] in
                        sheet?.dismissAnimated()
                        AyuSettings.shared.update { $0.messageBubbleRadius = r }
                    })
                }),
                ActionSheetItemGroup(items: [ActionSheetButtonItem(title: AyuStrings.get("Cancel", languageCode: lang), color: .accent, font: .bold, action: { [weak sheet] in sheet?.dismissAnimated() })])
            ])
            present(sheet)
        }))
        list.append(.toggle(2, 0, theme, AyuStrings.get("RemoveMessageTail", languageCode: lang), settings.removeMessageTail, false) { v in
            AyuSettings.shared.update { $0.removeMessageTail = v }
        })
        list.append(.toggle(3, 0, theme, AyuStrings.get("HideFastShare", languageCode: lang), settings.hideFastShare, false) { v in
            AyuSettings.shared.update { $0.hideFastShare = v }
        })
        list.append(.toggle(4, 0, theme, AyuStrings.get("SimpleQuotesAndReplies", languageCode: lang), settings.simpleQuotesAndReplies, false) { v in
            AyuSettings.shared.update { $0.simpleQuotesAndReplies = v }
        })
        list.append(.toggle(5, 0, theme, AyuStrings.get("SemiTransparentDeletedMessages", languageCode: lang), settings.semiTransparentDeletedMessages, false) { v in
            AyuSettings.shared.update { $0.semiTransparentDeletedMessages = v }
        })
        list.append(.toggle(6, 0, theme, AyuStrings.get("ReplaceMarksWithIcons", languageCode: lang), settings.replaceBottomInfoWithIcons, false) { v in
            AyuSettings.shared.update { $0.replaceBottomInfoWithIcons = v }
        })
        list.append(.input(7, 0, theme, AyuStrings.get("DeletedMarkText", languageCode: lang), settings.deletedMark) { text in
            AyuSettings.shared.update { $0.deletedMark = text }
        })
        list.append(.input(8, 0, theme, AyuStrings.get("EditedMarkText", languageCode: lang), settings.editedMark) { text in
            AyuSettings.shared.update { $0.editedMark = text }
        })

        // Stickers / Reactions / Bottom bar
        list.append(.toggle(20, 1, theme, AyuStrings.get("ShowOnlyAddedEmojisAndStickers", languageCode: lang), settings.showOnlyAddedEmojisAndStickers, false) { v in
            AyuSettings.shared.update { $0.showOnlyAddedEmojisAndStickers = v }
        })
        list.append(.toggle(21, 1, theme, AyuStrings.get("UnlimitedRecentStickers", languageCode: lang), settings.unlimitedRecentStickers, false) { v in
            AyuSettings.shared.update { $0.unlimitedRecentStickers = v }
        })
        list.append(.toggle(22, 1, theme, AyuStrings.get("HideReactionsChannels", languageCode: lang), settings.showChannelReactions, false) { v in
            AyuSettings.shared.update { $0.showChannelReactions = v }
        })
        list.append(.toggle(23, 1, theme, AyuStrings.get("HideReactionsGroups", languageCode: lang), settings.showGroupReactions, false) { v in
            AyuSettings.shared.update { $0.showGroupReactions = v }
        })
        list.append(.toggle(24, 1, theme, AyuStrings.get("HideReactionsPrivate", languageCode: lang), settings.showPrivateChatReactions, false) { v in
            AyuSettings.shared.update { $0.showPrivateChatReactions = v }
        })
        let bottomLabel: String
        switch settings.channelBottomButton {
        case .hidden: bottomLabel = AyuStrings.get("ChannelBottomButtonHide", languageCode: lang)
        case .muteUnmute: bottomLabel = AyuStrings.get("ChannelBottomButtonMute", languageCode: lang)
        case .discussWithFallback: bottomLabel = AyuStrings.get("ChannelBottomButtonDiscuss", languageCode: lang)
        }
        list.append(.disclosure(25, 1, theme, AyuStrings.get("ChannelBottomButton", languageCode: lang), bottomLabel, {
            let sheet = ActionSheetController(presentationData: presentationData)
            let options: [(AyuChannelBottomButton, String)] = [
                (.hidden, AyuStrings.get("ChannelBottomButtonHide", languageCode: lang)),
                (.muteUnmute, AyuStrings.get("ChannelBottomButtonMute", languageCode: lang)),
                (.discussWithFallback, AyuStrings.get("ChannelBottomButtonDiscuss", languageCode: lang))
            ]
            sheet.setItemGroups([
                ActionSheetItemGroup(items: options.map { val, title in
                    ActionSheetButtonItem(title: title, color: .accent, action: { [weak sheet] in
                        sheet?.dismissAnimated()
                        AyuSettings.shared.update { $0.channelBottomButton = val }
                    })
                }),
                ActionSheetItemGroup(items: [ActionSheetButtonItem(title: AyuStrings.get("Cancel", languageCode: lang), color: .accent, font: .bold, action: { [weak sheet] in sheet?.dismissAnimated() })])
            ])
            present(sheet)
        }))
        list.append(.toggle(26, 1, theme, AyuStrings.get("QuickAdminShortcuts", languageCode: lang), settings.quickAdminShortcuts, false) { v in
            AyuSettings.shared.update { $0.quickAdminShortcuts = v }
        })
        list.append(.toggle(27, 1, theme, AyuStrings.get("DisableGreetingSticker", languageCode: lang), settings.disableGreetingSticker, false) { v in
            AyuSettings.shared.update { $0.disableGreetingSticker = v }
        })

        // Context Menu visibility
        list.append(.sectionHeader(40, 2, theme, "Context Menu Actions"))
        list.append(.toggle(41, 2, theme, AyuStrings.get("ShowMessageShot", languageCode: lang), settings.showMessageShot, false) { v in
            AyuSettings.shared.update { $0.showMessageShot = v }
        })
        list.append(.toggle(42, 2, theme, AyuStrings.get("RepeatMessage", languageCode: lang), settings.showRepeatMessageInContextMenu == .visible, false) { v in
            AyuSettings.shared.update { $0.showRepeatMessageInContextMenu = v ? .visible : .hidden }
        })
        list.append(.toggle(43, 2, theme, AyuStrings.get("MessageDetails", languageCode: lang), settings.showMessageDetailsInContextMenu == .visible, false) { v in
            AyuSettings.shared.update { $0.showMessageDetailsInContextMenu = v ? .visible : .hidden }
        })
        list.append(.toggle(44, 2, theme, AyuStrings.get("HideMessage", languageCode: lang), settings.showHideMessageInContextMenu == .visible, false) { v in
            AyuSettings.shared.update { $0.showHideMessageInContextMenu = v ? .visible : .hidden }
        })
        list.append(.toggle(45, 2, theme, AyuStrings.get("AddFilter", languageCode: lang), settings.showAddFilterInContextMenu == .visible, false) { v in
            AyuSettings.shared.update { $0.showAddFilterInContextMenu = v ? .visible : .hidden }
        })
        list.append(.toggle(46, 2, theme, AyuStrings.get("UserMessages", languageCode: lang), settings.showUserMessagesInContextMenu == .visible, false) { v in
            AyuSettings.shared.update { $0.showUserMessagesInContextMenu = v ? .visible : .hidden }
        })
        return list
    }
}

// MARK: - 7. Other Preferences

public func ayuOtherPreferencesController(context: AccountContext) -> ViewController {
    return makeSimpleSettingsController(context: context, titleKey: "CategoryOther") { presentationData, settings, _, present, controllerRef in
        let lang = presentationData.strings.baseLanguageCode
        let theme = presentationData.theme
        let dbBytes = AyuDatabase.shared.databaseFileSizeBytes()
        let attBytes = AyuAttachmentsManager.shared.totalUsedBytes()

        var list: [AyuSettingEntry] = []
        list.append(.textFooter(1, 0, theme, "SQLite DB: \(String(format: "%.2f MB", Double(dbBytes) / 1048576.0))\nSaved Media: \(String(format: "%.2f MB", Double(attBytes) / 1048576.0))\nDeleted Cache Limit: \(settings.saveAttachmentsMaxSizeMB) MB"))

        list.append(.action(10, 1, theme, "Export Settings JSON", .generic, {
            if let data = try? JSONEncoder().encode(AyuSettings.shared.data),
               let str = String(data: data, encoding: .utf8) {
                UIPasteboard.general.string = str
                ayuPresentToast(on: controllerRef, text: "Settings JSON copied", context: context)
            }
        }))
        list.append(.action(11, 1, theme, "Import Settings JSON", .generic, {
            if let str = UIPasteboard.general.string,
               let data = str.data(using: .utf8),
               let decoded = try? JSONDecoder().decode(AyuSettingsData.self, from: data) {
                AyuSettings.shared.update { $0 = decoded }
                ayuPresentToast(on: controllerRef, text: "Settings imported", context: context)
            }
        }))
        list.append(.action(20, 2, theme, AyuStrings.get("ResetSettings", languageCode: lang), .destructive, {
            let alert = textAlertController(
                context: context,
                title: AyuStrings.get("ResetSettings", languageCode: lang),
                text: AyuStrings.get("ResetSettingsConfirm", languageCode: lang),
                actions: [
                    TextAlertAction(type: .genericAction, title: AyuStrings.get("Cancel", languageCode: lang), action: {}),
                    TextAlertAction(type: .destructiveAction, title: AyuStrings.get("ResetSettings", languageCode: lang), action: {
                        AyuSettings.shared.reset()
                        AyuStreamerModeManager.shared.updateOverlay()
                    })
                ]
            )
            present(alert)
        }))
        return list
    }
}
