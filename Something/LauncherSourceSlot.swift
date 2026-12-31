/// The places of the launcher sources, declared in the order that the launcher
/// lists their candidates. Moving a case moves its rows.
enum LauncherSourceSlot: CaseIterable {
    // The result comes first, as in Raycast: an expression rarely matches a
    // window or an application, and Return copies it.
    case calculator
    case unitConversion
    case currencyConversion
    case timeZoneConversion
    // A quicklink the user named comes before partial matches, so that `gh` opens it.
    case quicklink
    // A shortcut is often one letter, which most names contain, so its rows
    // come before every partial match. A `d` shortcut also beats the dictionary.
    case aiCommandShortcut
    case dictionary
    // Only `emoji` or a `:` prefix lists emoji, so their rows sit with the
    // other keyword rows.
    case emoji
    case window
    case application
    case repository
    // The title match takes partial words, such as `e`, which would push
    // windows and applications down if the rows came first.
    case aiCommandTitle
    // The commands match only their own names, so they would sit below up to
    // 50 file rows if they came after the files.
    case settings
    case scratch
    case capture
    case checkIn
    case task
    case file
    case webSearch
    case addTask
}
