import Testing
import UIKit
@testable import Smash

@Suite("Colours", .serialized)
struct SmashColorTests {
    private func changed(_ a: SmashColor.RGB, _ b: SmashColor.RGB) -> Bool {
        a.0 != b.0 || a.1 != b.1 || a.2 != b.2
    }

    private func luminance(_ rgb: SmashColor.RGB) -> Double {
        let channels = [rgb.0, rgb.1, rgb.2].map { value -> Double in
            let scaled = Double(value) / 255
            return scaled <= 0.04045 ? scaled / 12.92 : pow((scaled + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }

    private func contrastRatio(_ foreground: SmashColor.RGB, _ background: SmashColor.RGB) -> Double {
        let first = luminance(foreground)
        let second = luminance(background)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    @Test("Increase Contrast strengthens every semantic colour")
    func increaseContrastStrengthensEverySemanticColour() {
        let tokens: [SmashColor.Token] = [.winText, .lossText, .warningText, .infoText, .partnerText]
        let white: SmashColor.RGB = (255, 255, 255)
        let black: SmashColor.RGB = (0, 0, 0)

        for token in tokens {
            let light = SmashColor.resolved(token, style: .light, contrast: .normal)
            let highLight = SmashColor.resolved(token, style: .light, contrast: .high)
            let dark = SmashColor.resolved(token, style: .dark, contrast: .normal)
            let highDark = SmashColor.resolved(token, style: .dark, contrast: .high)

            #expect(changed(light, highLight))
            #expect(changed(dark, highDark))
            #expect(contrastRatio(light, white) >= 4.5)
            #expect(contrastRatio(highLight, white) >= 7)
            #expect(contrastRatio(dark, black) >= 4.5)
            #expect(contrastRatio(highDark, black) >= 7)
        }
    }
}
