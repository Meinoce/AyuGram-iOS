import Foundation
import UIKit
import Vision
import UserNotifications
import Postbox
import TelegramCore
import SwiftSignalKit
import AccountContext

final class AyuDesk {
    typealias Action = (String, () -> Void)
    let context: AccountContext
    let m: EngineRawMessage
    let user: Int64
    let chat: Int64
    let key: String
    let prefs = UserDefaults.standard
    let db = AyuDatabase.shared

    init(_ context: AccountContext, _ message: EngineRawMessage) {
        self.context = context
        self.m = message
        self.user = context.account.peerId.toInt64()
        self.chat = message.id.peerId.toInt64()
        self.key = AyuAlerts.dialogKey(context, message.id.peerId)
    }

    static func show(_ title: String, _ text: String, _ actions: [Action] = [], inputs: [String] = [], submit: (([String]) -> Void)? = nil) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
            guard var top = UIApplication.shared.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
            while let next = top.presentedViewController { top = next }
            let alert = UIAlertController(title: title, message: text, preferredStyle: .alert)
            for label in inputs {
                alert.addTextField { field in
                    field.placeholder = label
                    field.autocapitalizationType = .none
                    field.autocorrectionType = .no
                }
            }
            if let submit {
                alert.addAction(UIAlertAction(title: "Далее", style: .default) { [weak alert] _ in
                    guard let fields = alert?.textFields else { return }
                    submit(fields.map { ($0.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) })
                })
            }
            for (name, action) in actions {
                alert.addAction(UIAlertAction(title: name, style: .default) { _ in action() })
            }
            alert.addAction(UIAlertAction(title: "Закрыть", style: .cancel))
            top.present(alert, animated: true)
        }
    }

    static func start(_ context: AccountContext) {
        let user = context.account.peerId.toInt64()
        let prefix = "\(context.account.id.int64)."
        let watched = (AyuSettings.shared.data.watchedDialogs ?? []).compactMap { key -> PeerId? in
            guard key.hasPrefix(prefix), let value = Int64(key.dropFirst(prefix.count)) else { return nil }
            return PeerId(value)
        }
        AyuMessagesInterceptor.checkWatched(account: context.account, peers: watched)
        DispatchQueue.global(qos: .utility).async { AyuDatabase.shared.sweep(user: user) }
    }

    func menu() {
        var items: [Action] = [
            ("История и поиск правок", { self.search() }),
            ("Вернусь позже · сводка", { self.pause() }),
            ("Карточка встречи", { self.meeting() }),
            ("Проверить фильтр", { self.previewFilterMenu() }),
            ("Хранение архива", { self.retention() }),
            ("Проверка адресата", { self.project() }),
            ("Тест двух устройств", { self.test() })
        ]
        if m.id.peerId.namespace == Namespaces.Peer.CloudChannel {
            items.append(("Публичные пересылки", { self.forwards() }))
        }
        Self.show("Инструменты чата", m.peers[m.id.peerId]?.debugDisplayTitle ?? "", items)
    }

    func local(_ done: @escaping ([EngineRawMessage]) -> Void) {
        let peer = m.id.peerId
        let _ = (context.account.postbox.transaction { transaction -> [EngineRawMessage] in
            var list: [EngineRawMessage] = []
            transaction.scanTopMessages(peerId: peer, namespace: Namespaces.Message.Cloud, limit: 1500) { item in
                list.append(item)
                return true
            }
            return list
        } |> deliverOnMainQueue).startStandalone(next: done)
    }

    static func date(_ seconds: Int32) -> String {
        DateFormatter.localizedString(from: Date(timeIntervalSince1970: Double(seconds)), dateStyle: .short, timeStyle: .short)
    }

    func edits(_ id: Int32) -> [AyuEditedMessageRecord] {
        db.editedMessages(userId: user, dialogId: chat, messageId: id)
    }

    static func tokens(_ text: String) -> [String] {
        let pattern = #"(?<![\p{L}\d])(?:0x[a-fA-F0-9]{40}|(?:bc1|[13T])[a-zA-Z0-9]{25,62}|[A-Z]{2}\d{2}(?: ?[A-Z0-9]){11,30}|(?:\d[ \-]?){11,19}\d)(?![\p{L}\d])"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        return re.matches(in: text, range: NSRange(text.startIndex..., in: text)).map {
            (text as NSString).substring(with: $0.range).replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "")
        }
    }

    func checkCopy(_ copy: @escaping () -> Void) {
        let now = Self.tokens(m.text)
        guard let old = edits(m.id.id).first(where: { !Self.tokens($0.text).isEmpty && Self.tokens($0.text) != now }) else { copy(); return }
        let before = Self.tokens(old.text).joined(separator: " ")
        let after = now.joined(separator: " ")
        let chars = Array(before)
        let marked = after.enumerated().map { i, c in i < chars.count && chars[i] == c ? String(c) : "[\(c)]" }.joined()
        Self.show("Изменены возможные реквизиты", "Было\n\(before)\nСейчас\n\(marked.isEmpty ? "Удалены" : marked)", [
            ("Исходная версия", { Self.show(Self.date(old.editDate), old.text) }),
            ("Скопировать текущую", copy)
        ])
    }

    static func recipientWarning(_ context: AccountContext, _ peer: PeerId, _ name: String, _ draft: String) -> String? {
        let user = context.account.peerId.toInt64()
        let rules = UserDefaults.standard.dictionary(forKey: "ayu.project.\(user)") as? [String: [String]] ?? [:]
        let matches = rules.keys.filter { draft.localizedCaseInsensitiveContains($0) && rules[$0]?.contains(String(peer.toInt64())) != true }
        guard !matches.isEmpty else { return nil }
        return "Аккаунт \(user) → \(name) (\(peer.toInt64()))\nМетки другого проекта — \(matches.joined(separator: ", ")). Нажмите отправку повторно только после проверки."
    }

    func project() {
        let id = "ayu.project.\(user)"
        var rules = prefs.dictionary(forKey: id) as? [String: [String]] ?? [:]
        let peer = String(chat)
        let list = rules.keys.sorted().map { ($0) + (rules[$0]?.contains(peer) == true ? " ✓" : "") }
        Self.show("Метки проектов", "Добавьте этот чат в разрешённые для метки. В других чатах появится предупреждение.\n" + list.joined(separator: "\n"), inputs: ["Метка или код проекта"]) { fields in
            let token = fields[0].lowercased()
            guard !token.isEmpty else { return }
            var peers = rules[token] ?? []
            Self.show(token, "Чатов в списке — \(peers.count)", [
                (peers.contains(peer) ? "Исключить этот чат" : "Разрешить этот чат", {
                    if peers.contains(peer) { peers.removeAll { $0 == peer } } else { peers.append(peer) }
                    rules[token] = peers
                    self.prefs.set(rules, forKey: id)
                }),
                ("Удалить правило", { rules.removeValue(forKey: token); self.prefs.set(rules, forKey: id) })
            ])
        }
    }

    func retention() {
        let current = AyuDatabase.retention(user: user, chat: chat)
        Self.show("Хранение в этом чате", "Дни по порядку — текст и правки, фото, видео, файлы и аудио.\nСейчас \(current). −1 бессрочно, 0 отключить. Для удалённой записи с подписью действует срок вложения. Очистка при запуске и применении.", inputs: ["Текст", "Фото", "Видео", "Файлы"]) { fields in
            let days = fields.compactMap { Int($0) }
            guard days.count == 4, days.allSatisfy({ (-1...36500).contains($0) }) else { Self.show("Введите четыре целых числа", "От -1 до 36500"); return }
            DispatchQueue.global(qos: .utility).async {
                let report = self.db.retentionPlan(user: self.user, chat: self.chat, days: days, apply: false)
                Self.show("Подтверждение очистки", "\(days)\n\(report)\nОчистку локального архива нельзя отменить.", [("Применить и очистить", {
                    self.prefs.set(days, forKey: "ayu.days.\(self.user).\(self.chat)")
                    DispatchQueue.global(qos: .utility).async {
                        Self.show("Архив", self.db.retentionPlan(user: self.user, chat: self.chat, days: days, apply: true))
                    }
                })])
            }
        }
    }

    func search() {
        Self.show("Поиск по правкам", "До 2 000 локальных версий этого чата. Пробелы в суммах игнорируются. Для исчезнувшего слова оставьте второе поле пустым.", inputs: ["Было", "Стало"]) { words in
            func norm(_ s: String) -> String { s.lowercased().filter { !$0.isWhitespace } }
            let a = norm(words[0]), b = norm(words[1])
            let rows = self.db.recentEdits(user: self.user, chat: self.chat)
            let _ = (self.context.account.postbox.transaction { transaction -> [AyuDesk.Action] in
                var latest = [Int32: String]()
                var actions: [AyuDesk.Action] = []
                for row in rows {
                    let id = MessageId(peerId: self.m.id.peerId, namespace: Namespaces.Message.Cloud, id: row.messageId)
                    defer { latest[row.messageId] = row.text }
                    guard a.isEmpty || norm(row.text).contains(a),
                          let next = latest[row.messageId] ?? transaction.getMessage(id)?.text else { continue }
                    if b.isEmpty {
                        if !a.isEmpty && norm(next).contains(a) { continue }
                    } else if !norm(next).contains(b) { continue }
                    let label = "#\(row.messageId) · \(Self.date(row.entityCreateDate))"
                    actions.append((label, { Self.show(label, "Было\n\(row.text)\n\nСтало\n\(next)") }))
                    if actions.count == 20 { break }
                }
                return actions
            } |> deliverOnMainQueue).startStandalone(next: { items in
                Self.show("Последние совпадения", "Найдено до 20 — \(items.count). Указано время обнаружения.", items)
            })
        }
    }

    func pause() {
        let id = "ayu.pause." + key
        let mark = prefs.integer(forKey: id)
        let reset: Action = ("Вернусь позже · начать отсчёт", {
            self.prefs.set(Int(Date().timeIntervalSince1970), forKey: id)
            Self.show("Отсчёт начат", "Откройте сводку при возвращении.")
        })
        guard mark > 0 else { Self.show("Сводка", "Сравнить локальную историю с моментом ухода.", [reset]); return }
        local { messages in
            let edits = self.db.recentEdits(user: self.user, chat: self.chat).filter { $0.entityCreateDate >= mark && $0.date < mark }
            let gone = self.db.deletedMessages(userId: self.user, dialogId: self.chat, limit: 1500).filter { $0.entityCreateDate >= mark && $0.date < mark }
            let fresh = messages.filter { $0.timestamp >= mark }
            let mine = Set(messages.filter { $0.author?.id.toInt64() == self.user }.map { $0.id })
            let replies = fresh.filter { item in item.attributes.contains { attr in
                guard let reply = attr as? ReplyMessageAttribute else { return false }
                return mine.contains(reply.messageId)
            } }
            let parts = [
                "Новых — \(fresh.count)",
                "Ответов вам — \(replies.count)\n" + replies.prefix(6).map { String($0.text.prefix(90)) }.joined(separator: "\n"),
                "Правок старых — \(edits.count)\n" + edits.prefix(6).map { "#\($0.messageId) · \($0.text.prefix(90))" }.joined(separator: "\n"),
                "Удалений старых — \(gone.count)\n" + gone.prefix(6).map { "#\($0.messageId) · \($0.text.prefix(90))" }.joined(separator: "\n")
            ]
            Self.show("С момента паузы", parts.joined(separator: "\n\n") + "\nТолько локальная выборка, возможны пропуски.", [reset, ("Завершить", { self.prefs.removeObject(forKey: id) })])
        }
    }

    func previewFilterMenu() {
        let id = "ayu.preview.\(user).\(chat)"
        let current = prefs.stringArray(forKey: id)?.first ?? "нет"
        Self.show("Репетиция фильтра", "Локальное правило чата — \(current). Проверка входящих за семь дней, до 1 500 последних сообщений. Изменения видны при повторном входе в чат.", [
            ("Снять правило", { self.prefs.removeObject(forKey: id) }),
            ("Отметить автора как важного", {
                guard let author = self.m.author else { return }
                let name = "ayu.important." + self.key
                var ids = self.prefs.stringArray(forKey: name) ?? []
                let value = String(author.id.toInt64())
                if ids.contains(value) { ids.removeAll { $0 == value } } else { ids.append(value) }
                self.prefs.set(ids, forKey: name)
                Self.show("Важные авторы", ids.contains(value) ? "Добавлен" : "Исключён")
            })
        ], inputs: ["Слово или фраза"]) { fields in
            let term = fields[0]
            guard !term.isEmpty else { return }
            self.local { list in
                let cutoff = Int32(Date().timeIntervalSince1970) - 7 * 86400
                let matched = list.filter { item in
                    item.timestamp >= cutoff && item.flags.contains(.Incoming) && AyuFiltersManager.shared.extractFilterableText(from: item).localizedCaseInsensitiveContains(term)
                }
                let mine = Set(list.filter { $0.author?.id.toInt64() == self.user }.map { $0.id })
                self.preview(id, term, matched, mine, false)
            }
        }
    }

    func preview(_ id: String, _ term: String, _ list: [EngineRawMessage], _ mine: Set<MessageId>, _ keep: Bool) {
        let important = prefs.stringArray(forKey: "ayu.important." + key) ?? []
        var count = 0, replies = 0, mentions = 0, contacts = 0
        for item in list {
            let reply = item.attributes.compactMap { $0 as? ReplyMessageAttribute }.first
            if keep && reply != nil { continue }
            count += 1
            if let reply, mine.contains(reply.messageId) { replies += 1 }
            if item.text.contains("@") { mentions += 1 }
            if let author = item.author, important.contains(String(author.id.toInt64())) { contacts += 1 }
        }
        Self.show(term, "Скрыто — \(count)\nОтветов вам — \(replies)\nС @ — \(mentions)\nВажных авторов — \(contacts)\nДля действия правила включите фильтры AyuGram.", [
            (keep ? "Скрывать и ответы" : "Оставлять ответы", { self.preview(id, term, list, mine, !keep) }),
            ("Применить к чату", { self.prefs.set([term, keep ? "1" : "0"], forKey: id) })
        ])
    }

    func meeting() {
        let id = "ayu.meeting." + key
        var sources = prefs.stringArray(forKey: id) ?? []
        let current = String(m.id.id)
        let actions: [Action] = [
            (sources.contains(current) ? "Убрать это сообщение" : "Добавить это сообщение", {
                if sources.contains(current) { sources.removeAll { $0 == current } } else { sources.append(current) }
                self.prefs.set(sources, forKey: id)
                self.meeting()
            }),
            ("Удалить карточку и напоминание", {
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
                self.prefs.removeObject(forKey: id)
                self.prefs.removeObject(forKey: id + ".version")
            })
        ]
        guard !sources.isEmpty else { Self.show("Встреча", "Добавьте сообщения о времени, месте и участниках через их меню.", actions); return }
        let _ = (context.account.postbox.transaction { transaction -> [EngineRawMessage] in
            sources.compactMap { token -> EngineRawMessage? in
                guard let value = Int32(token) else { return nil }
                return transaction.getMessage(MessageId(peerId: self.m.id.peerId, namespace: Namespaces.Message.Cloud, id: value))
            }
        } |> deliverOnMainQueue).startStandalone(next: { messages in
            let version = messages.map { "\($0.id.id)-\($0.attributes.compactMap { ($0 as? EditedMessageAttribute)?.date }.first ?? $0.timestamp)" }
            let old = self.prefs.stringArray(forKey: id + ".version")
            let changed = old != nil && old != version
            let body = messages.map { "#\($0.id.id) · \($0.author?.debugDisplayTitle ?? "")\n\($0.text.prefix(400))" }.joined(separator: "\n")
            let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue | NSTextCheckingResult.CheckingType.address.rawValue)
            let data = messages.map { $0.text }.joined(separator: "\n")
            let hits = detector?.matches(in: data, range: NSRange(data.startIndex..., in: data)) ?? []
            let highlights = hits.map { (data as NSString).substring(with: $0.range) }.joined(separator: " · ")
            var buttons = actions
            let formatter = DateFormatter()
            formatter.dateFormat = "dd.MM.yyyy HH:mm"
            let suggested = hits.compactMap { $0.date }.first.map { formatter.string(from: $0) } ?? ""
            buttons.append(("Назначить напоминание", {
                Self.show("Время встречи", "Местное время. Проверьте дату \(suggested). Пустое поле принимает подсказку.", inputs: ["дд.мм.гггг чч:мм"]) { fields in
                    guard let date = formatter.date(from: fields[0].isEmpty ? suggested : fields[0]), date.timeIntervalSinceNow > 1 else { Self.show("Неверная дата", "Укажите время в будущем."); return }
                    let content = UNMutableNotificationContent()
                    content.title = "AyuGram"
                    content.body = "Напоминание о встрече"
                    content.sound = .default
                    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
                    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { error in
                        if error == nil { self.prefs.set(version, forKey: id + ".version") }
                        Self.show("Встреча", error?.localizedDescription ?? "Запланировано на \(formatter.string(from: date)). Проверьте разрешение уведомлений.")
                    }
                }
            }))
            Self.show(changed ? "Встреча изменилась" : "Встреча", (changed ? "Проверьте напоминание. Оно не изменено автоматически.\n" : "") + highlights + "\n" + body + "\nНедоступно источников — \(sources.count - messages.count)", buttons)
        })
    }

    static func received(_ context: AccountContext, _ id: MessageId, _ text: String, _ active: Bool) {
        guard text.hasPrefix("AYU-") else { return }
        let name = "ayu.test." + AyuAlerts.dialogKey(context, id.peerId)
        let defaults = UserDefaults.standard
        guard let code = defaults.string(forKey: name), !code.isEmpty else { return }
        if text == code + "-1" && active {
            defaults.set("Получено в приложении", forKey: name + ".1")
        } else if text == code + "-2" {
            defaults.set(active ? "Синхронизация в открытом клиенте" : "Получено процессом в фоне", forKey: name + ".2")
        }
    }

    func test() {
        let name = "ayu.test." + key
        var buttons: [Action] = [("Новый тест", {
            self.prefs.set("AYU-" + String(Int.random(in: 10000...99999)), forKey: name)
            for suffix in [".1", ".2", ".seen"] { self.prefs.removeObject(forKey: name + suffix) }
            AyuAlerts.check(ru: true) { report in Self.show("Локальная проверка", report, [("Дальше", { self.test() })]) }
        })]
        guard let code = prefs.string(forKey: name) else { Self.show("Тест двух устройств", "Нужен собеседник с другим аккаунтом в этом чате.", buttons); return }
        buttons.append(("Видел второй баннер AyuGram на экране блокировки", { self.prefs.set(true, forKey: name + ".seen"); self.test() }))
        let first = prefs.string(forKey: name + ".1") ?? "Ожидание"
        let second = prefs.string(forKey: name + ".2") ?? "Нет события"
        let status = prefs.bool(forKey: name + ".seen") ? "Баннер подтверждён вручную" : "Баннер не подтверждён"
        Self.show("Тест двух устройств", "Попросите прислать в этот чат \(code)-1 при открытом приложении, затем \(code)-2 при заблокированном экране. Вернитесь сюда для проверки.\n1. \(first)\n2. \(second)\n\(status). Тип доставки APNs не доказан.", buttons)
    }

    func forwards() {
        let stats = StoryStatsPublicForwardsContext(account: context.account, subject: .message(messageId: m.id))
        self.page(stats)
    }

    func page(_ stats: StoryStatsPublicForwardsContext) {
        let _ = (stats.state |> filter { $0.hasLoadedOnce && !$0.isLoadingMore } |> take(1) |> deliverOnMainQueue).startStandalone(next: { state in
            let versions = self.edits(self.m.id.id)
            let total = self.m.attributes.compactMap { ($0 as? ForwardCountMessageAttribute)?.count }.first ?? 0
            var events = versions.map { ($0.editDate, "Источник · \($0.text.prefix(90))") }
            let changed = self.m.attributes.compactMap { ($0 as? EditedMessageAttribute)?.date }.first ?? self.m.timestamp
            events.append((changed, "Сейчас · \(self.m.text.prefix(90))"))
            for entry in state.forwards {
                switch entry {
                case let .message(value):
                    let item = value._asMessage()
                    let old = !item.text.isEmpty && item.text != self.m.text && versions.contains { $0.text == item.text }
                    let name = item.peers[item.id.peerId]?.debugDisplayTitle ?? "Публикация"
                    events.append((item.timestamp, "\(name) · \(old ? "Старая версия" : "Копия") · \(item.text.prefix(90))"))
                case .story:
                    continue
                }
            }
            let timeline = events.sorted { $0.0 < $1.0 }.map { "\(Self.date($0.0)) · \($0.1)" }.joined(separator: "\n")
            let summary = "Всего \(total), публичных по API \(state.count), загружено \(state.forwards.count), прочих направлений \(max(0, total - Int(state.count))). Пустой ответ возможен без прав на статистику. Истории не сравниваются."
            var buttons: [Action] = []
            if state.canLoadMore {
                buttons.append(("Загрузить ещё", { stats.loadMore(); self.page(stats) }))
            }
            Self.show("Публичные пересылки", summary + "\n\n" + timeline, buttons)
        })
    }

    static func inspect(_ context: AccountContext, _ messages: [EngineRawMessage], _ proceed: @escaping () -> Void) {
        guard !messages.isEmpty else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            var notes: [String] = []
            var plain: [String] = []
            var scanned = 0
            let types = NSTextCheckingResult.CheckingType.phoneNumber.rawValue | NSTextCheckingResult.CheckingType.link.rawValue
            let detector = try? NSDataDetector(types: types)
            func redact(_ s: String) -> String {
                let hits = detector?.matches(in: s, range: NSRange(s.startIndex..., in: s)) ?? []
                let buffer = NSMutableString(string: s)
                for hit in hits.reversed() {
                    notes.append((s as NSString).substring(with: hit.range))
                    buffer.replaceCharacters(in: hit.range, with: "[скрыто]")
                }
                return buffer as String
            }
            for item in messages {
                if let author = item.forwardInfo?.author ?? item.author { notes.append("Автор · " + author.debugDisplayTitle) }
                if let quote = item.attributes.compactMap({ ($0 as? ReplyMessageAttribute)?.quote }).first {
                    notes.append("Цитата · " + String(quote.text.prefix(140)))
                }
                plain.append(redact(item.text))
                for media in item.media {
                    if let file = media as? TelegramMediaFile {
                        notes.append("Файл · \(file.fileName ?? "без имени"), содержимое не проверено")
                    }
                    guard let photo = media as? TelegramMediaImage else { continue }
                    guard scanned < 5, !item.containsSecretMedia, !item.isCopyProtected(),
                          let rep = largestImageRepresentation(photo.representations),
                          let path = context.account.postbox.mediaBox.completedResourcePath(rep.resource) else {
                        notes.append("Фото не проверено")
                        continue
                    }
                    scanned += 1
                    if #available(iOS 13.0, *) {
                        let codes = VNDetectBarcodesRequest()
                        let text = VNRecognizeTextRequest()
                        text.recognitionLevel = .accurate
                        do {
                            try VNImageRequestHandler(url: URL(fileURLWithPath: path), options: [:]).perform([codes, text])
                            for code in codes.results ?? [] {
                                notes.append("Код · \(code.payloadStringValue ?? "найден")")
                            }
                            let lines = (text.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                            _ = redact(lines.joined(separator: "\n"))
                        } catch { notes.append("Фото не удалось проверить") }
                    } else { notes.append("Распознавание требует iOS 13") }
                }
            }
            var buttons: [Action] = [("Продолжить пересылку", proceed)]
            let safe = plain.joined(separator: "\n")
            if !safe.isEmpty && !messages.contains(where: { $0.containsSecretMedia || $0.isCopyProtected() }) {
                buttons.append(("Проверить копию без медиа", {
                    Self.show("Только текст, без вложений", safe, [("Скопировать текст", {
                        UIPasteboard.general.setItems([["public.utf8-plain-text": safe]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
                    })])
                }))
            }
            Self.show("Перед пересылкой", "Проверьте подписи и данные. Распознавание может пропустить детали. Исходник не изменён.\n\n" + notes.prefix(35).joined(separator: "\n"), buttons)
        }
    }
}
