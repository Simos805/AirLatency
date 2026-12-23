import Foundation

/// Κείμενο στη γλώσσα του συστήματος. Οι μεταφράσεις είναι στο Localizations.txt.
func L(_ key: String) -> String { Bundle.main.localizedString(forKey: key, value: nil, table: nil) }

/// Για γλώσσες που γράφονται από δεξιά, όπως αραβικά και εβραϊκά.
let isRightToLeft: Bool = {
    let language = Bundle.main.preferredLocalizations.first ?? "en"
    return Locale.Language(identifier: language).characterDirection == .rightToLeft
}()
