@testable import PhantomArchiver

extension RarToolService {
    /// A RAR tool a test stands in for, never the one on the Mac: there or not (the app's own, at 7.23, when there),
    /// with Create's request for it answered by `ensure`; removing it does nothing.
    static func standIn(available: Bool, ensure: @escaping () -> Bool = { true }) -> RarToolService {
        RarToolService(available: { available }, state: { available ? .own(version: "RAR 7.23") : .missing }, ensure: ensure,
                       remove: {})
    }
}
