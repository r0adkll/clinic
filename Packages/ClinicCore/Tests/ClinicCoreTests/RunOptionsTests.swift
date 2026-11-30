import Foundation
import Testing
@testable import ClinicCore

/// Run options (ADR-237): the blasty-barrels configurations folded into one *Play* with flags.
@Suite struct RunOptionsTests {
    static let json = """
    {
      "version": 1,
      "configurations": [
        { "id": "play", "name": "Play", "icon": "gamecontroller",
          "command": "godot --path . {{resolution}} -- {{ screen }} {{autoplay}} {{extras}} --seed={{seed}} {{unknown}}",
          "options": [
            { "id": "screen", "label": "Screen", "type": "choice",
              "choices": [{ "label": "Title", "value": "" }, { "label": "Shop", "value": "--screen=shop" }, "--screen=perk"],
              "default": "Shop" },
            { "id": "resolution", "type": "choice", "choices": [{ "label": "Portrait", "value": "" },
                                                                 { "label": "Landscape", "value": "--resolution 1280x800" }] },
            { "id": "autoplay", "label": "Autoplay", "type": "boolean", "ifTrue": "--autoplay" },
            { "id": "extras", "label": "Extras", "type": "multi", "choices": ["--fps", "--mute", "--god"], "default": ["--mute"] },
            { "id": "seed", "label": "Seed", "type": "text", "x-hint": 7 }
          ] }
      ]
    }
    """

    static func play() throws -> RunConfiguration {
        try #require(RunConfigurationFile.decode(Data(json.utf8)).configuration("play"))
    }

    @Test func decodesEveryKindAndChoiceShorthand() throws {
        let play = try Self.play()
        let options = try #require(play.options)
        #expect(play.hasOptions)
        #expect(options.map(\.kind) == [.choice, .choice, .boolean, .multi, .text])
        #expect(options[0].choices[2] == RunOption.Choice(label: "--screen=perk", value: "--screen=perk"))
        #expect(options[0].choices[0] == RunOption.Choice(label: "Title", value: ""))
        #expect(options[4].extra["x-hint"] == .number(7))
        #expect(options[1].title == "resolution")
    }

    @Test func roundTripsThroughTheEncoder() throws {
        let file = try RunConfigurationFile.decode(Data(Self.json.utf8))
        let again = try RunConfigurationFile.decode(file.encoded())
        #expect(again == file)
        let text = String(decoding: try file.encoded(), as: UTF8.self)
        #expect(text.contains(#""--screen=perk""#))      // a label equal to its value stays a bare string
        #expect(!text.contains(#""label" : "resolution""#))
    }

    @Test func defaultsComeFromTheFileThenTheFirstChoice() throws {
        let values = RunOptions.values(for: try Self.play())
        #expect(values["screen"] == .text("--screen=shop"))   // `default` named a label
        #expect(values["resolution"] == .text(""))
        #expect(values["autoplay"] == .flag(false))
        #expect(values["extras"] == .list(["--mute"]))
        #expect(values["seed"] == .text(""))
    }

    @Test func rememberedValuesThatNoLongerFitFallBack() throws {
        let values = RunOptions.values(for: try Self.play(),
                                       remembered: ["screen": .text("--screen=gone"), "autoplay": .flag(true), "extras": .list(["--god", "--fps"])],
                                       overrides: ["resolution": .text("landscape")])
        #expect(values["screen"] == .text("--screen=shop"))
        #expect(values["autoplay"] == .flag(true))
        #expect(values["extras"] == .list(["--fps", "--god"]))   // the file's order
        #expect(values["resolution"] == .text("--resolution 1280x800"))
    }

    @Test func resolvesPlaceholdersQuotingOnlyTypedText() throws {
        let play = try Self.play()
        let values: [String: RunOptionValue] = ["screen": .text("--screen=perk"), "autoplay": .flag(true),
                                                "resolution": .text("--resolution 1280x800"), "seed": .text("it's 42"), "extras": .list([])]
        #expect(RunOptions.resolve(play, values: values, shell: "/bin/zsh")
                == #"godot --path . --resolution 1280x800 -- --screen=perk --autoplay  --seed='it'\''s 42' {{unknown}}"#)
        #expect(RunOptions.resolve(play, values: values, shell: "/opt/homebrew/bin/fish")
                == #"godot --path . --resolution 1280x800 -- --screen=perk --autoplay  --seed='it\'s 42' {{unknown}}"#)
    }

    @Test func fishQuotingEscapesBackslashes() {
        #expect(RunOptions.quote(#"a\b"#, shell: "fish") == #"'a\\b'"#)
        #expect(RunOptions.quote(#"a\b"#, shell: "/bin/bash") == #"'a\b'"#)
    }

    @Test func booleansWithoutTextsInsertTrueOrFalse() {
        let plain = RunOption(id: "verbose", kind: .boolean)
        #expect(RunOptions.raw(plain, .flag(true)) == "true")
        #expect(RunOptions.raw(plain, .flag(false)) == "false")
        let flag = RunOption(id: "v", kind: .boolean, ifTrue: "-v")
        #expect(RunOptions.raw(flag, .flag(false)) == "")
    }

    @Test func exportsPrefixedEnvironment() throws {
        let env = RunOptions.environment(try Self.play(), values: ["seed": .text("it's 42")])
        #expect(env["CLINIC_OPTION_SEED"] == "it's 42")
        #expect(env["CLINIC_OPTION_SCREEN"] == "--screen=shop")
        #expect(env["CLINIC_OPTION_EXTRAS"] == "--mute")
        #expect(RunOption(id: "dark-mode", kind: .boolean).environmentKey == "CLINIC_OPTION_DARK_MODE")
    }

    @Test func listsPlaceholdersInOrder() {
        #expect(RunOptions.placeholders(in: "a {{x}} {{ y }} {{x}} {{bad id}} {{") == ["x", "y"])
    }

    @Test func validatesAgentValues() throws {
        let options = try #require(try Self.play().options)
        #expect(RunOptions.validated(.text("shop"), for: options[0]) == .text("--screen=shop"))
        #expect(RunOptions.validated(.text("nope"), for: options[0]) == nil)
        #expect(RunOptions.validated(.text("on"), for: options[2]) == .flag(true))
        #expect(RunOptions.validated(.list(["--fps", "--nope"]), for: options[3]) == nil)
        #expect(RunOptions.validated(.flag(true), for: options[4]) == .text("true"))
    }

    @Test func summarisesWhatARunUsed() throws {
        let play = try Self.play()
        #expect(RunOptions.summary(play, values: ["autoplay": .flag(true), "seed": .text("42")])
                == "Screen: Shop · resolution: Portrait · Autoplay · Extras: --mute · Seed: 42")
    }

    @Test func trustCoversOptionsButKeepsOldFingerprints() throws {
        let bare = RunConfiguration(id: "a", name: "A", command: "make run")
        var withOptions = bare
        withOptions.options = []
        #expect(RunTrust.fingerprint(bare) == RunTrust.fingerprint(withOptions))
        withOptions.options = [RunOption(id: "x", kind: .choice, choices: [.init(label: "A", value: "--a")])]
        let first = RunTrust.fingerprint(withOptions)
        #expect(first != RunTrust.fingerprint(bare))
        withOptions.options?[0].label = "Renamed"
        withOptions.options?[0].defaultValue = .text("--a")
        #expect(RunTrust.fingerprint(withOptions) == first)       // labels and defaults run nothing
        withOptions.options?[0].choices.append(.init(label: "Evil", value: "; rm -rf ~"))
        #expect(RunTrust.fingerprint(withOptions) != first)
    }

    @Test func stateRemembersValues() throws {
        var state = ClinicState()
        state.runOptionsByProject["/p"] = ["play": ["screen": .text("--screen=shop"), "autoplay": .flag(true), "extras": .list(["--fps"])]]
        let data = try JSONEncoder().encode(state)
        let back = try JSONDecoder().decode(ClinicState.self, from: data)
        #expect(back.runOptionsByProject == state.runOptionsByProject)
    }
}
