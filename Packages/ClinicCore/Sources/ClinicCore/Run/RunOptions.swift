import Foundation

/// A flag a configuration takes per run (ADR-237): picked in the options sheet before each run from the
/// UI, remembered per project, and substituted into the command wherever `{{id}}` appears.
public struct RunOption: Codable, Sendable, Equatable, Hashable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable, Identifiable {
        case choice, boolean, text, multi
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .choice: "Choice"
            case .boolean: "Checkbox"
            case .text: "Text"
            case .multi: "Several choices"
            }
        }
    }

    /// One entry of a choice or multi-choice. `value` is inserted into the command as written (it comes
    /// from the trusted file, so it may hold several words, `--resolution 1280x800`); `label` is what
    /// the sheet shows. A bare string in the file is both.
    public struct Choice: Codable, Sendable, Equatable, Hashable {
        public var label: String
        public var value: String

        public init(label: String, value: String) { self.label = label; self.value = value }

        public init(from decoder: Decoder) throws {
            if let s = try? decoder.singleValueContainer().decode(String.self) {
                label = s; value = s; return
            }
            let c = try decoder.container(keyedBy: AnyKey.self)
            let value = try c.decodeIfPresent(String.self, forKey: AnyKey("value")) ?? ""
            let label = try c.decodeIfPresent(String.self, forKey: AnyKey("label"))
            self.value = value
            self.label = label.flatMap { $0.isEmpty ? nil : $0 } ?? (value.isEmpty ? "None" : value)
        }

        public func encode(to encoder: Encoder) throws {
            if label == value {
                var c = encoder.singleValueContainer()
                try c.encode(value)
            } else {
                var c = encoder.container(keyedBy: AnyKey.self)
                try c.encode(label, forKey: AnyKey("label"))
                try c.encode(value, forKey: AnyKey("value"))
            }
        }
    }

    /// The placeholder's name: `{{id}}` in the command, `CLINIC_OPTION_<ID>` in the environment.
    public var id: String
    public var label: String?
    public var kind: Kind
    /// A choice's or multi-choice's entries.
    public var choices: [Choice]
    /// What a checkbox inserts when on and off. With neither given it inserts `true` or `false`.
    public var ifTrue: String?
    public var ifFalse: String?
    /// The first value, before the user has picked one: a choice's value (or label), a checkbox's
    /// bool, a text, or a multi-choice's values.
    public var defaultValue: RunOptionValue?
    public var extra: [String: JSONValue] = [:]

    public init(id: String, label: String? = nil, kind: Kind, choices: [Choice] = [], ifTrue: String? = nil,
                ifFalse: String? = nil, defaultValue: RunOptionValue? = nil) {
        self.id = id; self.label = label; self.kind = kind; self.choices = choices
        self.ifTrue = ifTrue; self.ifFalse = ifFalse; self.defaultValue = defaultValue
    }

    public var title: String { label.flatMap { $0.isEmpty ? nil : $0 } ?? id }

    /// `CLINIC_OPTION_SCREEN` for `screen`: prefixed so an option named `path` can never replace `PATH`.
    public var environmentKey: String {
        let body = id.uppercased().unicodeScalars.map { CharacterSet.alphanumerics.contains($0) && $0.isASCII ? String($0) : "_" }.joined()
        return "CLINIC_OPTION_" + body
    }

    /// Letters, digits, `-` and `_`: what a placeholder may be called.
    public static func isValidId(_ id: String) -> Bool {
        !id.isEmpty && id.unicodeScalars.allSatisfy { ($0.isASCII && CharacterSet.alphanumerics.contains($0)) || $0 == "-" || $0 == "_" }
    }

    private static let known: Set<String> = ["id", "label", "type", "choices", "ifTrue", "ifFalse", "default"]

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        id = try c.decode(String.self, forKey: AnyKey("id"))
        label = try c.decodeIfPresent(String.self, forKey: AnyKey("label"))
        // An unknown type (a newer Clinic's) reads as text rather than failing the whole file.
        kind = (try? c.decodeIfPresent(String.self, forKey: AnyKey("type"))).flatMap { $0.flatMap(Kind.init(rawValue:)) } ?? .text
        choices = try c.decodeIfPresent([Choice].self, forKey: AnyKey("choices")) ?? []
        ifTrue = try c.decodeIfPresent(String.self, forKey: AnyKey("ifTrue"))
        ifFalse = try c.decodeIfPresent(String.self, forKey: AnyKey("ifFalse"))
        defaultValue = try? c.decodeIfPresent(RunOptionValue.self, forKey: AnyKey("default"))
        for key in c.allKeys where !Self.known.contains(key.stringValue) {
            extra[key.stringValue] = try c.decode(JSONValue.self, forKey: key)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.encode(id, forKey: AnyKey("id"))
        if let label, !label.isEmpty, label != id { try c.encode(label, forKey: AnyKey("label")) }
        try c.encode(kind.rawValue, forKey: AnyKey("type"))
        if kind == .choice || kind == .multi { try c.encode(choices, forKey: AnyKey("choices")) }
        if kind == .boolean {
            try c.encodeIfPresent(ifTrue, forKey: AnyKey("ifTrue"))
            try c.encodeIfPresent(ifFalse, forKey: AnyKey("ifFalse"))
        }
        try c.encodeIfPresent(defaultValue, forKey: AnyKey("default"))
        for (k, v) in extra where !Self.known.contains(k) { try c.encode(v, forKey: AnyKey(k)) }
    }
}

/// An option's value: a choice's value or a text (`text`), a checkbox (`flag`), or a multi-choice's
/// values (`list`). JSON: a string, a bool, or an array of strings.
public enum RunOptionValue: Codable, Sendable, Equatable, Hashable {
    case text(String)
    case flag(Bool)
    case list([String])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let b = try? c.decode(Bool.self) { self = .flag(b) }
        else if let s = try? c.decode(String.self) { self = .text(s) }
        else if let a = try? c.decode([String].self) { self = .list(a) }
        else if let n = try? c.decode(Double.self) { self = .text(n.rounded() == n ? String(Int64(n)) : String(n)) }
        else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "An option value is a string, a bool or a list of strings.") }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .text(let s): try c.encode(s)
        case .flag(let b): try c.encode(b)
        case .list(let a): try c.encode(a)
        }
    }
}

/// Turning options and their values into a command (ADR-237).
public enum RunOptions {
    /// `value` made valid for `option`: a choice must be one of its values (a label is accepted and
    /// mapped to its value), a multi-choice keeps only known values in the file's order. Nil when it
    /// cannot be read as this option's value at all.
    public static func validated(_ value: RunOptionValue, for option: RunOption) -> RunOptionValue? {
        switch option.kind {
        case .choice:
            guard case .text(let s) = value else { return nil }
            return choice(matching: s, in: option).map { .text($0.value) }
        case .multi:
            let wanted: [String]
            switch value {
            case .list(let a): wanted = a
            case .text(let s): wanted = s.isEmpty ? [] : [s]
            case .flag: return nil
            }
            var picked: Set<String> = []
            for w in wanted {
                guard let c = choice(matching: w, in: option) else { return nil }
                picked.insert(c.value)
            }
            return .list(option.choices.map(\.value).filter(picked.contains))
        case .boolean:
            switch value {
            case .flag(let b): return .flag(b)
            case .text(let s):
                switch s.lowercased() {
                case "true", "on", "yes", "1": return .flag(true)
                case "false", "off", "no", "0", "": return .flag(false)
                default: return nil
                }
            case .list: return nil
            }
        case .text:
            switch value {
            case .text(let s): return .text(s)
            case .flag(let b): return .text(b ? "true" : "false")
            case .list(let a): return .text(a.joined(separator: " "))
            }
        }
    }

    /// A choice by value first, then by label ignoring case.
    private static func choice(matching s: String, in option: RunOption) -> RunOption.Choice? {
        option.choices.first { $0.value == s } ?? option.choices.first { $0.label.compare(s, options: .caseInsensitive) == .orderedSame }
    }

    /// The option's value before anyone has picked one: its valid `default`, else the first choice, no
    /// choices, off, or empty.
    public static func defaultValue(for option: RunOption) -> RunOptionValue {
        if let d = option.defaultValue, let v = validated(d, for: option) { return v }
        switch option.kind {
        case .choice: return .text(option.choices.first?.value ?? "")
        case .multi: return .list([])
        case .boolean: return .flag(false)
        case .text: return .text("")
        }
    }

    /// A value for every option of `config`: `overrides` first, then `remembered`, then the default.
    /// Values that no longer fit (a choice since removed from the file) fall back the same way.
    public static func values(for config: RunConfiguration, remembered: [String: RunOptionValue] = [:],
                              overrides: [String: RunOptionValue] = [:]) -> [String: RunOptionValue] {
        var out: [String: RunOptionValue] = [:]
        for option in config.options ?? [] {
            out[option.id] = overrides[option.id].flatMap { validated($0, for: option) }
                ?? remembered[option.id].flatMap { validated($0, for: option) }
                ?? defaultValue(for: option)
        }
        return out
    }

    /// What the option stands for, unquoted: a choice's value, the picked values joined by spaces, a
    /// checkbox's on or off text, or the text itself. This is the environment variable's value.
    public static func raw(_ option: RunOption, _ value: RunOptionValue) -> String {
        switch (option.kind, validated(value, for: option) ?? defaultValue(for: option)) {
        case (.boolean, .flag(let on)):
            if option.ifTrue == nil, option.ifFalse == nil { return on ? "true" : "false" }
            return (on ? option.ifTrue : option.ifFalse) ?? ""
        case (_, .text(let s)): return s
        case (_, .list(let a)): return a.joined(separator: " ")
        case (_, .flag(let b)): return b ? "true" : "false"
        }
    }

    /// What replaces `{{id}}`. Values from the file (choices, a checkbox's texts) go in as written, so
    /// one can carry several arguments; a typed text is quoted for `shell`, so it is always one argument
    /// and never shell syntax. An empty text inserts nothing.
    public static func expansion(_ option: RunOption, _ value: RunOptionValue, shell: String) -> String {
        let s = raw(option, value)
        guard option.kind == .text, !s.isEmpty else { return s }
        return quote(s, shell: shell)
    }

    /// Single quotes for the user's shell. fish reads `\\` and `\'` inside single quotes, so its form
    /// escapes both; POSIX shells end the quote around each `'`.
    public static func quote(_ s: String, shell: String) -> String {
        if isFish(shell) {
            return "'" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'") + "'"
        }
        return "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func isFish(_ shell: String) -> Bool { (shell as NSString).lastPathComponent == "fish" }

    /// The command with every `{{id}}` (spaces inside the braces allowed) replaced by its option's
    /// expansion. A placeholder that names no option is left as written, for the editor to point out.
    public static func resolve(_ config: RunConfiguration, values: [String: RunOptionValue], shell: String) -> String {
        guard let command = config.command else { return "" }
        let options = config.options ?? []
        guard !options.isEmpty else { return command }
        let byId = Dictionary(options.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let all = Self.values(for: config, remembered: values)
        return replacingPlaceholders(in: command) { id in
            byId[id].map { expansion($0, all[id] ?? defaultValue(for: $0), shell: shell) }
        }
    }

    /// `CLINIC_OPTION_<ID>` for each option, with its unquoted value.
    public static func environment(_ config: RunConfiguration, values: [String: RunOptionValue]) -> [String: String] {
        let all = Self.values(for: config, remembered: values)
        var env: [String: String] = [:]
        for option in config.options ?? [] { env[option.environmentKey] = raw(option, all[option.id] ?? defaultValue(for: option)) }
        return env
    }

    /// The placeholder names a command uses, in order of first appearance.
    public static func placeholders(in command: String) -> [String] {
        var seen: [String] = []
        _ = replacingPlaceholders(in: command) { id in
            if !seen.contains(id) { seen.append(id) }
            return nil
        }
        return seen
    }

    /// Calls `replacement` for each `{{ name }}`; nil keeps the placeholder as written.
    private static func replacingPlaceholders(in command: String, _ replacement: (String) -> String?) -> String {
        var out = ""
        var rest = command[...]
        while let open = rest.range(of: "{{") {
            out += rest[..<open.lowerBound]
            let after = rest[open.upperBound...]
            guard let close = after.range(of: "}}") else { out += rest[open.lowerBound...]; return out }
            let name = after[..<close.lowerBound].trimmingCharacters(in: .whitespaces)
            if RunOption.isValidId(name), let text = replacement(name) { out += text }
            else { out += rest[open.lowerBound..<close.upperBound] }
            rest = after[close.upperBound...]
        }
        return out + rest
    }

    /// `Screen: Shop · Autoplay · Seed: 42`, for the pane header and the pill's tooltip. A checkbox
    /// that is off and an empty text are left out; nil when nothing is left.
    public static func summary(_ config: RunConfiguration, values: [String: RunOptionValue]) -> String? {
        let all = Self.values(for: config, remembered: values)
        let parts = (config.options ?? []).compactMap { option -> String? in
            guard let value = all[option.id] else { return nil }
            switch (option.kind, value) {
            case (.boolean, .flag(let on)): return on ? option.title : nil
            case (.choice, .text(let v)):
                return option.title + ": " + (option.choices.first { $0.value == v }?.label ?? v)
            case (.multi, .list(let vs)):
                guard !vs.isEmpty else { return nil }
                return option.title + ": " + vs.map { v in option.choices.first { $0.value == v }?.label ?? v }.joined(separator: ", ")
            case (.text, .text(let s)): return s.isEmpty ? nil : option.title + ": " + s
            default: return nil
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// What the trust fingerprint covers besides the command (ADR-237): each option's id, type and the
    /// texts it can insert. Labels and defaults change nothing that can run, so they are left out.
    static func trustMaterial(_ options: [RunOption]) -> String {
        options.sorted { $0.id < $1.id }.map { o in
            [o.id, o.kind.rawValue, o.choices.map(\.value).joined(separator: "\u{1D}"), o.ifTrue ?? "", o.ifFalse ?? ""]
                .joined(separator: "\u{1C}")
        }.joined(separator: "\u{1F}")
    }
}
