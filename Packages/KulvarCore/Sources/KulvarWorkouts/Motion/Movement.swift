import Foundation

/// The movement drawn for an exercise. Many exercises share one, and a few have none: those are shown with their text.
public struct Movement: Hashable, Sendable {
    public var pattern: StrengthPattern
    public var load = Load.none
    public var isSeated = false
    public var arms = StrengthPattern.Arms.both

    public var motion: Motion { pattern.motion(with: load, isSeated: isSeated, arms: arms) }

    init(pattern: StrengthPattern, load: Load = .none, isSeated: Bool = false, arms: StrengthPattern.Arms = .both) {
        (self.pattern, self.load, self.isSeated, self.arms) = (pattern, load, isSeated, arms)
    }

    init?(name: String, equipment: String, target: String) {
        let name = name.lowercased()
        func has(_ words: String...) -> Bool { words.contains { name.contains($0) } }
        guard !Self.undrawn.contains(where: { name.contains($0) }), let rule = Self.rules.first(where: { name.range(of: $0.0, options: .regularExpression) != nil })
        else { return nil }
        pattern = rule.1

        load =
            switch equipment {
            case "barbell", "olympic barbell", "ez barbell", "smith machine", "trap bar": .bar
            case "dumbbell": .dumbbells
            case "kettlebell": pattern == .kettlebellSwing || has("goblet") ? .kettlebell : .dumbbells
            case "cable", "band", "resistance band": .cable
            default: .none
            }
        isSeated = has("seated", "sitted", "on exercise ball", "stability ball", "bosu ball", "concentration", "scott", "preacher") && !has("standing")
        arms = has("alternat", "seesaw") ? .alternating : has("one arm", "single arm", "one hand", "unilateral", "concentration") ? .single : .both

        switch pattern {
        // The upper body does something else than the weight would need.
        case .pushUp, .plank, .sidePlank, .dip, .barDip, .pullUp, .invertedRow, .crunch, .bicycleCrunch, .legRaise, .hangingLegRaise,
            .legPress, .legExtension, .legCurl, .backExtension, .run, .mountainClimber, .jumpingJack, .hipAbduction, .hipExtension, .twist:
            load = .none
        case .squat where has("goblet", "front", "zercher", "clean"), .squat where load == .cable: pattern = .frontSquat
        case .squat, .lunge, .calfRaise, .stepUp, .bridge: if load == .cable { load = .none }
        case .rollout: load = load == .bar ? .bar : .none
        case .benchPress where load == .cable, .benchPress where equipment.contains("machine") && load == .none: pattern = .chestPress
        case .fly where equipment == "leverage machine": pattern = .chestPress
        default: break
        }
    }

    /// Things the figure cannot show well: stretches, turns of a joint, holds of gymnasts, and combinations.
    private static let undrawn = [
        "stretch", "pose", "circles", "rotation", "pronation", "supination", "rotate", "get up", "windmill", "landmine", "maltese", "planche",
        "front lever", "back lever", "skin the cat", "flag", "throw", "judo", "boxing", "internal", "rotary", "handstand", "overhead carry", "slam",
        "medicine ball chest p", "roller hip", "roller side", "roller back", "roller seated", "bowling", "pallof", "figure 8", "iron cross", "around",
        "stalder", "bent press", "cuban", "tate press", "inchworm", "burpee", "muscle up", "muscle-up", "pike-to", "hindu", "side push", "thibaudeau",
        "squat jump step", "renegade", "180", "jefferson", "neck side", "stork", "lunge with bicep", "lunge triceps", "curl squat",
        "and press", "to shoulder press", "to press", "to front raise", "raise and pullover", "press sit-up", "push sit-up", "with rear fly", "scapula",
        "elevator", "svend", "twist lift", "finger curl", "overhead squat", "weighted kneeling step", "weighted lunge", "side hip (on", "reverse plank",
        "reverse push-up", "(wall)", "squatting curl", "squat row", "bodyweight squatting", "bodyweight standing close", "bodyweight standing one",
        "bodyweight standing row", "farmers", "bike walk", "elliptical", "monster walk", "jump rope", "standing crunch", "kneeling crunch",
        "seated crunch", "side crunch", "calf press", "donkey", "seated good", "inverse leg", "glute-ham", "seated leg curl", "kneeling leg curl",
        "single leg curl", "diagonal kick", "seated fly", "lying supine", "lying wide curl", "lying bicep", "lying close-grip curl",
        "side lying", "overhead curl", "overhead biceps", "prone", "spider curl", "leg concentration", "pike push", "back wrist curl",
        "kneeling triceps", "(with towel)", "hip adduction", "seated hip", "seated leg raise", "sitted", "supine reverse", "standing twist",
        "kneeling twist", "cable twist", "cable seated twist", "twist row", "twisting pull", "wrist rollerer", "bench hip extension", "lying preacher",
        "standing chest press", "leg on", "front lateral",
    ]

    /// The first rule that fits the name wins.
    private static let rules: [(String, StrengthPattern)] = [
        ("mountain climber|bear crawl", .mountainClimber),
        ("jack jump|star jump|jumping jack|astride", .jumpingJack),
        ("swing$|kettlebell swing", .kettlebellSwing),
        ("thruster", .thruster),
        ("snatch|jerk", .snatch),
        (" clean$|clean from|power clean|two arm clean|sumo high pull", .clean),
        ("calf|calves|toe raise", .calfRaise),
        ("wrist curl|wrist rollerer", .wristCurl),
        ("leg press|leg wide press|lying squat", .legPress),
        ("leg extension", .legExtension),
        ("leg curl|hamstring curl|femoral|glute-ham", .legCurl),
        ("step-up|step up", .stepUp),
        ("pull through", .hinge),
        ("lunge|split squat", .lunge),
        ("side plank|side bridge", .sidePlank),
        ("pullover", .pullover),
        ("hip abduction|hip abductor|hip adduction", .hipAbduction),
        ("hip extension|rear drive", .hipExtension),
        ("rollerout|roller body|fallout|wheel run", .rollout),
        ("upright row", .uprightRow),
        ("squat row|squatting row|standing row|standing close-grip (one arm )?row|standing one arm row", .seatedRow),
        ("squat", .squat),
        ("deadlift|good morning|rack pull", .hinge),
        ("shrug", .shrug),
        ("bicycle|air bike|cross body crunch|elbow-to-knee|elbow to knee|dead bug", .bicycleCrunch),
        ("russian twist|seated twist|kneeling twist|cable twist|standing twist", .twist),
        ("side bend|side bent", .sideBend),
        ("hanging|captains chair|vertical leg raise", .hangingLegRaise),
        ("glute bridge|hip thrust|hip lift|hip raise [(]bent|low glute|pelvic tilt into|smith hip raise|lying lifting|decline bridge|bridge with", .bridge),
        ("leg raise( |$)|leg-hip|leg hip|reverse crunch|flutter|butt-ups|bottoms-up", .legRaise),
        ("crunch|sit-up|sit up|curl-up|v-up|cocoons|tuck", .crunch),
        ("plank", .plank),
        ("straight arm pulldown|pushdown [(]straight", .straightArmPulldown),
        ("pushdown|triceps press", .pushdown),
        ("kickback|bent over (one arm |two arm )?triceps", .kickback),
        ("hyperextension|hyper |back extension|lower back curl", .backExtension),
        ("rear (delt|lateral|later|fly)|revers(e)? fly|deltoid rear|t-raise|high reverse", .reverseFly),
        ("lateral raise|y-raise|incline raise|dumbbell raise", .lateralRaise),
        ("front raise|forward raise|shoulder raise|front shoulder raise|alternate raise", .frontRaise),
        ("skull|lying.*(extension|triceps)|supine triceps|jm bench|(decline|incline).*(extension|tricep)|face press|anti gravity", .lyingExtension),
        ("tricep.*extension|overhead.*extension|french press|concentration extension|one arm extension|bench extension", .overheadExtension),
        ("push-up|push up", .pushUp),
        ("chin-up", .pullUp),
        ("three bench dip|bench dip|reverse dip|elbow dips|dips floor", .dip),
        ("chest dip|ring dips|triceps dip on|impossible dips|parallel bars|straight bar dip|korean|triceps dip [(]knee|seated dip|dip$|tricep dips", .barDip),
        (" dip| dips", .dip),
        ("pulldown|front pulldown", .pulldown),
        ("pull-up|pull up|chin-up|chin-ups| chin$|rope climb", .pullUp),
        ("bent.over row", .bentRow),
        ("inverted row|suspended row|lying row", .invertedRow),
        ("seated.*row|cable.*row|vertical row|high row|twisting pull", .seatedRow),
        (" row|row$", .bentRow),
        ("hammer curl", .hammerCurl),
        ("curl", .curl),
        ("fly|crossover|cross-over|breeding", .fly),
        ("incline.*press|press.*incline", .inclinePress),
        ("seated chest press|standing chest press|twisting chest press", .chestPress),
        (
            "bench press|chest press|floor press|lying.*press|decline.*press|close.grip press|press on (exercise ball|floor)|pin presses|hammer press|bench press|reverse.grip press",
            .benchPress
        ),
        ("press", .overheadPress),
        ("^run|run$|run [(]|sprint|walk|treadmill|high knee|short stride|jump rope|quick feet", .run),
    ]
}

extension Exercise {
    public var movement: Movement? { Movement(name: name, equipment: equipment, target: target) }

    /// Muscles the figure lights up, the main one first.
    public var muscles: [Muscle] {
        ([target] + secondary).compactMap(Muscle.init(describing:)).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}

extension Muscle {
    init?(describing text: String) {
        func has(_ words: String...) -> Bool { words.contains { text.contains($0) } }
        if has("ab", "oblique", "core", "waist"), !has("abduct") {
            self = .abs
        } else if has("quad", "hip flexor", "adductor", "groin", "thigh") {
            self = .quads
        } else if has("hamstring") {
            self = .hamstrings
        } else if has("glute", "abductor") {
            self = .glutes
        } else if has("calves", "soleus", "ankle", "shin") {
            self = .calves
        } else if has("pectoral", "chest", "serratus") {
            self = .chest
        } else if has("delt", "shoulder", "rotator") {
            self = .shoulders
        } else if has("tricep") {
            self = .triceps
        } else if has("bicep", "brachialis") {
            self = .biceps
        } else if has("forearm", "wrist", "grip", "hand") {
            self = .forearms
        } else if has("back", "lat", "trap", "spine", "rhomboid") {
            self = .back
        } else {
            return nil
        }
    }
}
