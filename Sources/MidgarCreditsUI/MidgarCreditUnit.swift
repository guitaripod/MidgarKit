/// What ``MidgarCreditStoreView`` calls the app's credits: credits, or minutes in an app where one credit buys a minute
/// of a service (Psybeam's live translation), so the store speaks the unit the rest of the app shows.
public enum MidgarCreditUnit: Sendable, Equatable {
    case credits
    case minutes
}
