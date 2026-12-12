/// The four age categories the state app store laws use (Texas Business and Commerce Code 121.021 and its peers).
public enum AgeCategory: String, Sendable, CaseIterable, Comparable {
    case under13
    case from13To15
    case from16To17
    case adult

    /// The age gates the package asks Apple for. A regulated region may substitute its own gates; `init(lowerBound:upperBound:)`
    /// copes with that by reading the lower bound conservatively.
    public static let ageGates: (Int, Int, Int) = (13, 16, 18)

    /// Maps Apple's range onto a category. Apple reports a nil lower bound for "below the lowest gate" and a nil upper bound
    /// for "at or above the highest gate". When Apple's gates differ from ours, the category comes from the lower bound,
    /// which never places a person in an older category than their range allows. Returns nil when neither bound is set.
    public init?(lowerBound: Int?, upperBound: Int?) {
        switch (lowerBound, upperBound) {
        case (nil, nil):
            return nil
        case (nil, .some):
            self = .under13
        case let (.some(lower), _):
            if lower >= 18 { self = .adult }
            else if lower >= 16 { self = .from16To17 }
            else if lower >= 13 { self = .from13To15 }
            else { self = .under13 }
        }
    }

    public var isMinor: Bool { self != .adult }

    private var rank: Int {
        switch self {
        case .under13: 0
        case .from13To15: 1
        case .from16To17: 2
        case .adult: 3
        }
    }

    public static func < (lhs: AgeCategory, rhs: AgeCategory) -> Bool { lhs.rank < rhs.rank }
}
