import Foundation
import StrandCore

/// The bridge to `CoachFigureCheck`, for a page that holds a reply and what the model was given. The coach engine itself is
/// shared Swift and calls the check directly; nothing is stored and nothing leaves the phone.
enum CoreCoachCheck {
    static func run(_ op: String, _ args: [String: Any]) -> String? {
        switch op {
        case "check.coach":
            // {reply, language?, context, tools: [text], wearer: [text], earlier?: [text], today?: "yyyy-MM-dd", certain?: bool}
            let evidence = CoachFigureCheck.Evidence(context: args["context"] as? String ?? "", tools: args["tools"] as? [String] ?? [],
                                                     wearer: args["wearer"] as? [String] ?? [], earlier: args["earlier"] as? [String] ?? [])
            var result = CoachFigureCheck.check(reply: args["reply"] as? String ?? "", language: args["language"] as? String ?? CoreLocalization.language ?? "en",
                                                evidence: evidence, today: args["today"] as? String)
            // The narrower choice: only what is wrong beside its own measure and day.
            if args["certain"] as? Bool == true { result.figures.removeAll { $0.status == .notCovered && !$0.certain } }
            return CoreRead.json(result)
        default: return nil
        }
    }
}
