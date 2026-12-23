import Foundation
import Testing
@testable import Nobuyomi

@Suite("Player buttons from mpv commands")
@MainActor
struct MPVButtonsTests {
    private let folder = URL(fileURLWithPath: "/Player")
    private let shaders = URL(fileURLWithPath: "/Player/Shaders")

    private func program(_ text: String, isPrimary: Bool = false) -> MPVButtonProgram {
        MPVButtons.program(text, id: 3, isPrimary: isPrimary, folder: folder, shaders: shaders)
    }

    @Test func anime4KsInputConfBecomesButtonsTitledByTheirText() {
        let text = """
        # Anime4K
        CTRL+1 no-osd change-list glsl-shaders set "~~/shaders/Anime4K_Clamp_Highlights.glsl:~~/shaders/Anime4K_Upscale_CNN_x2_VL.glsl"; show-text "Anime4K: Mode A (HQ)"
        CTRL+0 no-osd change-list glsl-shaders clr ""; show-text "GLSL shaders cleared"
        RIGHT seek 5
        d cycle deband #! Video > Deband
        #  set speed 2 #! Speed > 2x
        # a note with no title
        """
        let buttons = MPVButtons.buttons(fromInputConf: text)
        #expect(buttons.map { $0.title } == ["Anime4K: Mode A (HQ)", "GLSL shaders cleared", "Video › Deband", "Speed › 2x"])
        #expect(buttons.allSatisfy { $0.fromInputConf })
        #expect(Set(buttons.map { $0.id }).count == buttons.count)
        #expect(buttons[2].press == "cycle deband")
        #expect(buttons[3].press == "set speed 2")
    }

    @Test func shaderPathsPointAtKurasFolders() {
        let read = program(#"no-osd change-list glsl-shaders set "~~/shaders/A.glsl:~~/Shaders/B.glsl"; show-text "Mode A""#)
        #expect(read.problem == nil)
        #expect(read.actions == [
            .mpv(#"no-osd change-list glsl-shaders set "/Player/Shaders/A.glsl:/Player/Shaders/B.glsl""#),
            .showText("Mode A")
        ])
        #expect(MPVButtons.expandPaths("~~/x.conf", folder: folder, shaders: shaders) == "/Player/x.conf")
    }

    @Test func semicolonsInsideQuotesDontSplitCommands() {
        #expect(MPVButtons.commands(in: #"show-text "a; b"; cycle pause"#) == [#"show-text "a; b""#, "cycle pause"])
        #expect(MPVButtons.arguments(in: #"show-text "say \"hi\"" 2000"#) == ["show-text", #"say "hi""#, "2000"])
    }

    @Test func aniyomiLinesThatAreOnePlainCallRun() {
        let read = program("""
        -- toggle debanding
        mp.set_property_bool("deband", true)
        mp.command("cycle-values hwdec auto no")
        mp.commandv("change-list", "glsl-shaders", "toggle", "~~/shaders/A.glsl")
        aniyomi.show_text('Debanding on')
        aniyomi.seek_by(85)
        aniyomi.pauseunpause()
        aniyomi.set_button_title("Button $id")
        aniyomi.hide_ui()
        """)
        #expect(read.problem == nil)
        #expect(read.actions == [
            .mpv(#"set "deband" "yes""#),
            .mpv("cycle-values hwdec auto no"),
            .mpv(#""change-list" "glsl-shaders" "toggle" "/Player/Shaders/A.glsl""#),
            .showText("Debanding on"),
            .mpv("seek 85 relative"),
            .mpv("cycle pause"),
            .title("Button 3"),
            .controls(.hide)
        ])
    }

    @Test func linesThatNeedLuaStopTheWholeButton() {
        let read = program("""
        cycle deband
        local deband = mp.get_property_bool("deband")
        mp.set_property_bool("deband", not deband)
        """)
        #expect(read.actions.isEmpty)
        #expect(read.problem?.hasPrefix("Line 2") == true)
        #expect(program(#"aniyomi.set_button_title("+" .. length .. " s")"#).problem != nil)
        #expect(program("aniyomi.int_picker(\"Length\", \"%ds\", 0, 255, 1, \"user-data/x\")").problem != nil)
    }

    @Test func commandsThatWouldStopThePlayerOrNeedScriptsAreRefused() {
        #expect(program("quit").problem != nil)
        #expect(program("cycle pause; stop").problem != nil)
        #expect(program("script-binding uosc/menu").problem != nil)
        #expect(program("set vo null").problem != nil)
        #expect(program("no-osd set gpu-api opengl").problem != nil)
        #expect(program("playlist-next").actions == [.nextEpisode])
        #expect(program("ignore").isEmpty)
    }

    @Test func primaryFillsIn() {
        #expect(program(#"mp.osd_message("$isPrimary")"#, isPrimary: true).actions == [.showText("true")])
    }

    @Test func handWrittenFilesNeedOnlyTitlesAndLines() throws {
        let json = #"""
        [{"title": "Deband", "press": "cycle deband", "primary": true},
         {"title": "Mode A", "press": "cycle pause", "primary": true, "id": 1},
         {"title": "  ", "press": "quit"}]
        """#
        let buttons = MPVButtons.decode(Data(json.utf8))
        #expect(buttons.map { $0.title } == ["Deband", "Mode A"])
        #expect(buttons.filter { $0.isPrimary }.count == 1)
        #expect(Set(buttons.map { $0.id }).count == 2)
        let again = MPVButtons.decode(try MPVButtons.encode(buttons))
        #expect(again == buttons)
    }

    @Test func theExamplesAllRunHere() {
        for button in MPVButtons.examples(startingAt: 1) {
            #expect(program(button.press).problem == nil, "\(button.title)")
            #expect(program(button.longPress).problem == nil, "\(button.title)")
        }
    }

    @Test func pressingRunsCommandsInOrderAndShowsText() async {
        let target = FakeTarget()
        let buttons = PlayerScriptButtons()
        let button = MPVButton(id: 1, title: "Deband", press: "cycle deband\nshow-text \"Deband: ${deband}\"\naniyomi.hide_button()", isPrimary: true)
        buttons.reload([button])
        var messages: [String] = []
        let handlers = PlayerScriptButtons.Handlers(message: { messages.append($0) }, controls: { _ in }, nextEpisode: nil)
        #expect(buttons.primary == button)
        await buttons.press(button, on: target, handlers: handlers)
        #expect(target.ran == ["cycle deband"])
        #expect(messages == ["Deband: yes"])
        #expect(buttons.primary == nil)

        let broken = MPVButton(id: 2, title: "Lua", press: "local x = 1")
        await buttons.press(broken, on: target, handlers: handlers)
        #expect(target.ran == ["cycle deband"])
        #expect(messages.last?.contains("can't run here") == true)
    }
}

@MainActor
private final class FakeTarget: MPVButtonTarget {
    var ran: [String] = []

    func runCommandLine(_ text: String) async -> String? {
        ran.append(text)
        return nil
    }

    func expandText(_ text: String) async -> String {
        text.replacingOccurrences(of: "${deband}", with: "yes")
    }
}
