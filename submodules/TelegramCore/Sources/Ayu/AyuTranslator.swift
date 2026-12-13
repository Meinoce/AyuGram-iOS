import Foundation
import SwiftSignalKit

public final class AyuTranslator: @unchecked Sendable {
    public static let shared = AyuTranslator()

    private let lock = NSLock()
    private var cache: [String: String] = [:]

    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        return URLSession(configuration: configuration)
    }()

    private init() {}

    public func translate(text: String, to targetLanguage: String, provider: AyuTranslationProvider) -> Signal<String?, NoError> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .single(nil) }

        let cacheKey = "\(provider.rawValue):\(targetLanguage):\(trimmed)"
        self.lock.lock()
        let cached = self.cache[cacheKey]
        self.lock.unlock()
        if let cached {
            return .single(cached)
        }

        switch provider {
        case .google:
            return self.translateGoogle(text: trimmed, to: targetLanguage)
            |> map { [weak self] result in
                if let result {
                    self?.storeCache(key: cacheKey, value: result)
                }
                return result
            }
        case .yandex:
            return self.translateYandex(text: trimmed, to: targetLanguage)
            |> map { [weak self] result in
                if let result {
                    self?.storeCache(key: cacheKey, value: result)
                }
                return result
            }
        case .telegram, .native:
            return .single(nil)
        }
    }

    private func storeCache(key: String, value: String) {
        self.lock.lock()
        if self.cache.count >= 500 {
            self.cache.removeAll()
        }
        self.cache[key] = value
        self.lock.unlock()
    }

    private func translateGoogle(text: String, to targetLanguage: String) -> Signal<String?, NoError> {
        return Signal { subscriber in
            var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single")
            components?.queryItems = [
                URLQueryItem(name: "client", value: "gtx"),
                URLQueryItem(name: "sl", value: "auto"),
                URLQueryItem(name: "tl", value: targetLanguage),
                URLQueryItem(name: "dt", value: "t"),
                URLQueryItem(name: "q", value: text)
            ]
            guard let url = components?.url else {
                subscriber.putNext(nil)
                subscriber.putCompletion()
                return EmptyDisposable
            }

            var request = URLRequest(url: url, timeoutInterval: 10.0)
            request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

            let task = self.session.dataTask(with: request) { data, response, error in
                defer { subscriber.putCompletion() }
                guard error == nil, let response = response as? HTTPURLResponse,
                      (200..<300).contains(response.statusCode), let data,
                      let root = try? JSONSerialization.jsonObject(with: data) as? [Any],
                      let sentences = root.first as? [Any] else {
                    subscriber.putNext(nil)
                    return
                }
                var output = ""
                for item in sentences {
                    if let pair = item as? [Any], let chunk = pair.first as? String {
                        output += chunk
                    }
                }
                subscriber.putNext(output.isEmpty ? nil : output)
            }
            task.resume()
            return ActionDisposable {
                task.cancel()
            }
        }
    }

    private func translateYandex(text: String, to targetLanguage: String) -> Signal<String?, NoError> {
        return Signal { subscriber in
            var components = URLComponents(string: "https://translate.yandex.net/api/v1/tr.json/translate")
            components?.queryItems = [
                URLQueryItem(name: "srv", value: "android"),
                URLQueryItem(name: "lang", value: targetLanguage),
                URLQueryItem(name: "text", value: text)
            ]
            guard let url = components?.url else {
                subscriber.putNext(nil)
                subscriber.putCompletion()
                return EmptyDisposable
            }

            var request = URLRequest(url: url, timeoutInterval: 10.0)
            request.httpMethod = "POST"
            request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

            let task = self.session.dataTask(with: request) { data, response, error in
                defer { subscriber.putCompletion() }
                guard error == nil, let response = response as? HTTPURLResponse,
                      (200..<300).contains(response.statusCode), let data,
                      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let texts = root["text"] as? [String],
                      !texts.isEmpty else {
                    subscriber.putNext(nil)
                    return
                }
                subscriber.putNext(texts.joined(separator: "\n"))
            }
            task.resume()
            return ActionDisposable {
                task.cancel()
            }
        }
    }
}
