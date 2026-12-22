import Foundation

/// Finds lifts the way lifters type them. Case, punctuation, accents and
/// word order don't matter; "db", "ohp" and "rdl" are the words they stand
/// for, in the query and in a lift's name alike; and a lift answers to the
/// other names people use for it (`ExerciseNames`).
///
/// Best match first (`Match`); lifts that match equally well keep the
/// library's order. An empty search is the whole list, as it was.
enum ExerciseSearch {
    /// How well a lift answers a search, best first.
    enum Match: Int, Comparable {
        /// The lift's own name, as it is written.
        case name
        /// The same name with its short words spelled out: "dumbbell curl"
        /// for DB Curl.
        case sameName
        /// The name starts with it, at the end of a word, then inside one.
        case starts, startsInside
        /// Every word is in the name, whole, then the start of one.
        case words, partWords
        /// Another name for the lift, all of it, then part of it.
        case alias, partAlias
        /// Its name with its kit, its muscle or another name: "barbell
        /// squat", "shoulder press".
        case described
        /// The letters are somewhere in the name or the muscle.
        case letters

        static func < (a: Match, b: Match) -> Bool { a.rawValue < b.rawValue }
    }

    static func results(_ query: String, in list: [Exercise]) -> [Exercise] {
        let q = Phrase(query)
        guard !q.words.isEmpty else { return list }
        let raw = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return list.enumerated()
            .compactMap { i, e in match(q, raw: raw, e).map { (match: $0, place: i, lift: e) } }
            .sorted { ($0.match, $0.place) < ($1.match, $1.place) }
            .map(\.lift)
    }

    /// How a lift answers a search; nil when it doesn't.
    static func match(_ query: String, _ e: Exercise) -> Match? {
        match(Phrase(query), raw: query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), e)
    }

    private static func match(_ q: Phrase, raw: String, _ e: Exercise) -> Match? {
        guard !q.words.isEmpty else { return nil }
        let entry = entry(e)
        if q.written == entry.name.written { return .name }
        if q.joined == entry.name.joined { return .sameName }
        if entry.name.words.starts(with: q.words) { return .starts }
        if entry.name.joined.hasPrefix(q.joined) || entry.name.written.hasPrefix(q.written) { return .startsInside }
        if q.whole(in: entry.name.terms) { return .words }
        if q.starts(in: entry.name.terms) { return .partWords }
        if entry.aliases.contains(where: { $0.joined == q.joined }) { return .alias }
        if entry.aliases.contains(where: { $0.joined.hasPrefix(q.joined) || q.starts(in: $0.terms) }) { return .partAlias }
        let facts = entry.name.terms.union(entry.facts)
        if q.starts(in: facts) || entry.aliases.contains(where: { q.starts(in: facts.union($0.terms)) }) { return .described }
        // What the search found before it knew any words still counts, and
        // so do words run together ("dbcurl") or half typed ("pull d").
        if e.name.lowercased().contains(raw) || e.muscle.lowercased().contains(raw)
            || entry.name.tight.contains(q.tight) || entry.name.joined.contains(q.joined) { return .letters }
        return nil
    }

    // MARK: A lift's words

    private struct Entry {
        let name: Phrase
        let aliases: [Phrase]
        /// Its kit and its muscle.
        let facts: Set<String>

        init(_ e: Exercise) {
            name = Phrase(e.name)
            aliases = e.isCustom ? [] : (ExerciseNames.others[e.id] ?? []).map(Phrase.init)
            facts = Phrase(ExerciseSearch.kitWords(e.equipment)).terms.union(Phrase(e.muscle).terms)
        }
    }

    /// The library's lifts never change, so their words are worked out once.
    private static let library: [String: Entry] =
        Dictionary(ExerciseLibrary.all.map { ($0.id, Entry($0)) }, uniquingKeysWith: { first, _ in first })

    private static func entry(_ e: Exercise) -> Entry {
        if !e.isCustom, let known = library[e.id] { return known }
        return Entry(e)
    }

    private static func kitWords(_ kit: Equipment) -> String {
        switch kit {
        case .band: "Resistance band"
        case .weighted, .assisted: kit.rawValue + " bodyweight"
        default: kit.rawValue
        }
    }

    /// Words as the search compares them.
    private struct Phrase {
        /// As written: small letters and spaces, nothing spelled out.
        let written: String
        /// The same with no spaces.
        let tight: String
        /// Short words spelled out, plurals made single.
        let words: [String]
        /// The words with nothing between them: "pullup" is "pull up".
        let joined: String
        /// The words, and each pair of neighbours as one: "pull", "up" and
        /// "pullup", so either spelling finds it part-way through typing.
        let terms: Set<String>

        init(_ text: String) {
            let plain = ExerciseSearch.plain(text)
            written = plain.joined(separator: " ")
            tight = plain.joined()
            words = ExerciseSearch.pairs(in: plain.flatMap { word in
                let single = ExerciseSearch.single(word)
                return ExerciseNames.short[single] ?? [single]
            })
            joined = words.joined()
            terms = Set(words).union(zip(words, words.dropFirst()).map { $0 + $1 })
        }

        /// Every word is one of these.
        func whole(in terms: Set<String>) -> Bool { words.allSatisfy(terms.contains) }

        /// Every word is the start of one of these.
        func starts(in terms: Set<String>) -> Bool {
            words.allSatisfy { word in terms.contains { $0.hasPrefix(word) } }
        }
    }

    /// Small letters without accents, split at anything that isn't a letter
    /// or a digit. An apostrophe goes: "Farmer's" is "farmers".
    private static func plain(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "\u{2019}", with: "")
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    /// Two words that are one lift's word become it: "pull down" is
    /// "pulldown" (`ExerciseNames.pairs`).
    private static func pairs(in words: [String]) -> [String] {
        var out: [String] = []
        for word in words {
            if let last = out.last, let one = ExerciseNames.pairs["\(last) \(word)"] {
                out.removeLast()
                out += one
            } else {
                out.append(word)
            }
        }
        return out
    }

    /// "curls" is "curl", "presses" is "press", "triceps" is "tricep".
    /// Short words and "press" itself stay.
    private static func single(_ word: String) -> String {
        guard word.count > 3, word.hasSuffix("s"), !word.hasSuffix("ss") else { return word }
        if ["sses", "shes", "ches"].contains(where: word.hasSuffix) { return String(word.dropLast(2)) }
        return String(word.dropLast())
    }
}

/// The words lifters use for lifts, for search. Nothing here is shown.
enum ExerciseNames {
    /// Short words, what else they are typed as, and what they stand for.
    /// Keys are in the search's own form: small letters, one of a thing.
    static let short: [String: [String]] = [
        // Kit.
        "db": ["dumbbell"], "dbs": ["dumbbell"], "dumbell": ["dumbbell"],
        "bb": ["barbell"],
        "kb": ["kettlebell"], "kbs": ["kettlebell"], "kettleball": ["kettlebell"],
        "bw": ["bodyweight"],
        "ezbar": ["ez", "bar"],
        // Lifts.
        "ohp": ["overhead", "press"],
        "rdl": ["romanian", "deadlift"],
        "dl": ["deadlift"],
        "bss": ["bulgarian", "split", "squat"],
        "cgbp": ["close", "grip", "bench", "press"],
        "tgu": ["turkish", "get", "up"],
        "pressup": ["push", "up"],
        // How it is done.
        "one": ["single"], "1": ["single"],
        "sa": ["single", "arm"], "sl": ["single", "leg"],
        "legged": ["leg"],
        "bentover": ["bent", "over"],
        // Spelling.
        "ups": ["up"],
        "flye": ["fly"], "flie": ["fly"],
        "calve": ["calf"],
        "abs": ["core"],
    ]

    /// Two words typed for what the library writes as one, or says another
    /// way (a press-up is a push-up).
    static let pairs: [String: [String]] = [
        "pull down": ["pulldown"], "push down": ["pushdown"], "press down": ["pressdown"],
        "pull over": ["pullover"], "kick back": ["kickback"], "cross over": ["crossover"],
        "dead lift": ["deadlift"], "body weight": ["bodyweight"],
        "dumb bell": ["dumbbell"], "kettle bell": ["kettlebell"], "bar bell": ["barbell"],
        "press up": ["push", "up"],
    ]

    /// Other names for a library lift, by its id. Only names for the same
    /// movement: a pull-up isn't listed under chin-up, nor a stiff-leg
    /// deadlift under the Romanian one.
    static let others: [String: [String]] = [
        "bb-bench": ["flat bench press", "flat barbell press"],
        "bb-close": ["close grip bench press", "narrow grip bench press"],
        "bb-ohp": ["military press", "strict press", "standing shoulder press", "shoulder press"],
        "bb-seated-ohp": ["seated military press", "seated shoulder press", "seated barbell press"],
        "bb-row": ["bent over row", "bent over barbell row"],
        "bb-squat": ["barbell squat", "high bar squat", "low bar squat"],
        "bb-dead": ["conventional deadlift", "barbell deadlift"],
        "bb-thrust": ["barbell hip thrust", "hip thruster"],
        "bb-curl": ["standing curl", "straight bar curl"],
        "bb-trap": ["hex bar deadlift"],
        "bb-ez-curl": ["easy bar curl"],
        "bb-ez-skull": ["lying triceps extension", "lying ez bar extension"],
        "db-bench": ["flat dumbbell press", "dumbbell chest press"],
        "db-incline": ["incline dumbbell bench press"],
        "db-fly": ["chest fly", "pec fly", "flat fly"],
        "db-incline-fly": ["incline chest fly"],
        "db-squeeze": ["hex press", "crush press"],
        "db-ohp": ["dumbbell shoulder press", "seated dumbbell overhead press", "dumbbell military press"],
        "db-standing-ohp": ["dumbbell shoulder press", "standing dumbbell overhead press"],
        "db-1arm-press": ["single arm shoulder press", "single arm overhead press"],
        "db-lateral": ["side raise", "side lateral raise"],
        "db-lean-lateral": ["leaning side raise"],
        "db-front": ["front delt raise"],
        "db-rear": ["reverse fly", "bent over fly", "rear delt raise"],
        "db-chest-row": ["incline dumbbell row"],
        "db-renegade": ["plank row"],
        "db-skull": ["lying triceps extension", "lying dumbbell extension"],
        "db-overhead-ext": ["overhead triceps extension"],
        "db-split": ["rear foot elevated split squat", "rfess"],
        "db-sumo": ["plie squat"],
        "db-carry": ["farmers walk"],
        "db-suitcase": ["suitcase walk"],
        "kb-swing": ["russian swing"],
        "c-fly": ["cable crossover", "cable chest fly", "pec fly"],
        "c-pushdown": ["triceps pressdown", "cable pressdown", "rope pushdown"],
        "c-overhead": ["overhead rope extension", "overhead triceps extension"],
        "c-pulldown": ["lat pull", "cable pulldown"],
        "c-row": ["low row", "seated row"],
        "c-crunch": ["kneeling crunch", "rope crunch"],
        "m-chest": ["seated chest press"],
        "m-pec": ["pec fly", "machine fly", "machine chest fly", "butterfly"],
        "m-ext": ["knee extension", "quad extension"],
        "m-curl": ["hamstring curl"],
        "bw-dip": ["parallel bar dip", "triceps dip"],
        "bw-inverted": ["australian pull up", "bodyweight row"],
        "bw-squat": ["air squat"],
        "bw-bridge": ["hip bridge"],
        "bw-close-pushup": ["narrow push up", "triceps push up"],
        "bw-negative-pullup": ["eccentric pull up"],
        "bw-plank": ["front plank"],
    ]
}
