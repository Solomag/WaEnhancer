package com.wmods.wppenhacer.xposed.features.others

/**
 * Static catalog of the TinyASR speech models (github.com/dkaraush/tinyasr,
 * models hosted on huggingface.co/TelegramMessenger/TinyASR).
 *
 * Mirrors models.json (library/model version 11, TZF8): each recognizer file
 * serves a group of languages. We key by BASE language code (the part before the
 * first '-'), because that is what a language picker and tinylid work with; script
 * or region variants (sr-Latn, zh-Hant, ar-EG, ...) resolve to the same file.
 * English uses the dedicated en.tzf model (v11, ~25% fewer errors than the old
 * trilingual en-ru-uk.tzf, which now serves only ru/uk).
 *
 * Kept as a plain object with no native dependency so the settings UI can list
 * the languages without loading libtinyasr_jni.so. [LocalTranscriber] uses it to
 * turn the user's chosen languages into the set of model files to download/load.
 */
object TinyAsrCatalog {

    const val MODELS_BASE =
        "https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models/"

    /**
     * Version of the TinyASR engine (libtinyasr_jni.so) this APK was built with,
     * i.e. tinyasr_version(). A model file declares the minimum engine version it
     * needs (models.json "version"); the update checker never offers a model newer
     * than this, because only a new APK can carry a newer engine. Bump this when
     * tools/build-tinyasr.ps1 is rerun against a newer TinyASR release.
     */
    const val ENGINE_VERSION = 11

    /**
     * Upstream manifest: the authoritative list of models and the engine version
     * each one needs. Read by [LocalTranscriber]'s model-update check. Served from
     * the TinyASR repo so it tracks the engine we build from.
     */
    const val MODELS_JSON_URL =
        "https://raw.githubusercontent.com/dkaraush/tinyasr/main/models.json"

    /** ".../models/en.tzf.gz" -> "en.tzf" (the unpacked file name we store on disk). */
    fun fileFromUrl(url: String): String = url.substringAfterLast('/').removeSuffix(".gz")

    /** Base language code -> recognizer file name (unpacked .tzf). */
    val CODE_TO_FILE: Map<String, String> = buildMap {
        fun group(file: String, vararg codes: String) {
            for (c in codes) put(c, file)
        }
        group("en.tzf", "en")
        group("en-ru-uk.tzf", "ru", "uk")
        group("en-es-it-pt.tzf", "es", "it", "pt")
        group("fr-de.tzf", "fr", "de")
        group("pl-cs-sk.tzf", "pl", "cs", "sk")
        group("nl-sv-no-da-is-af.tzf", "nl", "sv", "no", "da", "is", "af")
        group("ro-sq.tzf", "ro", "sq")
        group("hu-fi-et.tzf", "hu", "fi", "et")
        group("el.tzf", "el")
        group("bg-sr-hr-bs-sl-mk.tzf", "bg", "sr", "hr", "bs", "sl", "mk")
        group("be.tzf", "be")
        group("lt-lv.tzf", "lt", "lv")
        group("hi-mr-ur.tzf", "hi", "mr", "ur")
        group("bn.tzf", "bn")
        group("gu-bn-pa-si-or-as.tzf", "gu", "pa", "si", "or", "as")
        group("ta-te-kn-ml.tzf", "ta", "te", "kn", "ml")
        group("zh.tzf", "zh")
        group("ja.tzf", "ja")
        group("yue.tzf", "yue")
        group("ko.tzf", "ko")
        group("ar.tzf", "ar")
        group("fa.tzf", "fa")
        group("am.tzf", "am")
        group("ku.tzf", "ku")
        group("he.tzf", "he")
        group("id-ms.tzf", "id", "ms")
        group("vi.tzf", "vi")
        group("th-lo.tzf", "th", "lo")
        group("my.tzf", "my")
        group("en-km.tzf", "km")
        group("tr-az.tzf", "tr", "az")
        group("uz.tzf", "uz")
        group("kk-ky.tzf", "kk", "ky")
        group("tg.tzf", "tg")
        group("tk.tzf", "tk")
        group("mn.tzf", "mn")
        group("tt-ba.tzf", "tt", "ba")
        group("ka-hy.tzf", "ka", "hy")
    }

    /** Normalize any code to its base ("sr-Latn" -> "sr", "EN" -> "en"). */
    fun baseCode(code: String): String =
        code.substringBefore('-').substringBefore('_').lowercase()

    /** All selectable base language codes. */
    fun baseCodes(): List<String> = CODE_TO_FILE.keys.toList()

    /** The recognizer file covering [code], or null if TinyASR has no model for it. */
    fun fileFor(code: String): String? = CODE_TO_FILE[baseCode(code)]

    /**
     * Comma-separated candidate codes for tinylid to choose among: every base
     * language the catalog has a model for. tinylid returns the likeliest of these,
     * so restricting to catalog languages means a detection always maps to a model
     * we can actually download.
     */
    fun detectCandidates(): String = CODE_TO_FILE.keys.joinToString(",")

    fun url(file: String): String = MODELS_BASE + file + ".gz"
}
