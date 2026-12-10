import CoreImage
import NatsuCore

/// Builds GPU-backed `CIFilter` chains for comic night filters, matching the visual
/// parameters in `src/styles/reader.css:L1531-L1545`:
/// - `.sepia`: `sepia(0.4) brightness(0.88) contrast(0.96)`
/// - `.dim`: `brightness(0.72) contrast(0.94)`
/// - `.invert`: `invert(1) hue-rotate(180deg) brightness(0.95)`
public enum ComicNightFilterPipeline {
    public static func filters(for nightFilter: ComicNightFilter) -> [CIFilter] {
        switch nightFilter {
        case .off:
            return []

        case .sepia:
            var result: [CIFilter] = []
            if let sepia = CIFilter(name: "CISepiaTone") {
                sepia.setValue(0.4, forKey: kCIInputIntensityKey)
                result.append(sepia)
            }
            if let controls = CIFilter(name: "CIColorControls") {
                controls.setValue(-0.12, forKey: kCIInputBrightnessKey)
                controls.setValue(0.96, forKey: kCIInputContrastKey)
                result.append(controls)
            }
            return result

        case .dim:
            guard let controls = CIFilter(name: "CIColorControls") else {
                return []
            }
            controls.setValue(-0.28, forKey: kCIInputBrightnessKey)
            controls.setValue(0.94, forKey: kCIInputContrastKey)
            return [controls]

        case .invert:
            var result: [CIFilter] = []
            if let invert = CIFilter(name: "CIColorInvert") {
                result.append(invert)
            }
            if let hue = CIFilter(name: "CIHueAdjust") {
                hue.setValue(Double.pi, forKey: kCIInputAngleKey)
                result.append(hue)
            }
            if let controls = CIFilter(name: "CIColorControls") {
                controls.setValue(-0.05, forKey: kCIInputBrightnessKey)
                result.append(controls)
            }
            return result
        }
    }
}
