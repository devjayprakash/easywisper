import Foundation

/// The set of languages exposed in the UI picker. `rawValue` is the ISO code whisper.cpp
/// expects ("auto" enables auto-detection). Kept intentionally small but covering the
/// common cases; whisper supports ~99 languages if you add more codes here.
enum WhisperLanguage: String, CaseIterable, Identifiable {
    case auto = "auto"
    case english = "en"
    case spanish = "es"
    case french = "fr"
    case german = "de"
    case italian = "it"
    case portuguese = "pt"
    case dutch = "nl"
    case russian = "ru"
    case ukrainian = "uk"
    case polish = "pl"
    case turkish = "tr"
    case arabic = "ar"
    case hindi = "hi"
    case bengali = "bn"
    case chinese = "zh"
    case japanese = "ja"
    case korean = "ko"
    case vietnamese = "vi"
    case indonesian = "id"
    case thai = "th"
    case hebrew = "he"
    case greek = "el"
    case swedish = "sv"
    case norwegian = "no"
    case danish = "da"
    case finnish = "fi"
    case czech = "cs"
    case romanian = "ro"
    case hungarian = "hu"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "Auto-detect"
        case .english: return "English"
        case .spanish: return "Spanish"
        case .french: return "French"
        case .german: return "German"
        case .italian: return "Italian"
        case .portuguese: return "Portuguese"
        case .dutch: return "Dutch"
        case .russian: return "Russian"
        case .ukrainian: return "Ukrainian"
        case .polish: return "Polish"
        case .turkish: return "Turkish"
        case .arabic: return "Arabic"
        case .hindi: return "Hindi"
        case .bengali: return "Bengali"
        case .chinese: return "Chinese"
        case .japanese: return "Japanese"
        case .korean: return "Korean"
        case .vietnamese: return "Vietnamese"
        case .indonesian: return "Indonesian"
        case .thai: return "Thai"
        case .hebrew: return "Hebrew"
        case .greek: return "Greek"
        case .swedish: return "Swedish"
        case .norwegian: return "Norwegian"
        case .danish: return "Danish"
        case .finnish: return "Finnish"
        case .czech: return "Czech"
        case .romanian: return "Romanian"
        case .hungarian: return "Hungarian"
        }
    }
}
