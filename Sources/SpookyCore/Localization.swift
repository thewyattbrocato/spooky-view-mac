// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: the English (US) and Dutch (NL)
// menus, dialogs and string tables in SpookyView.rc. Modified 2026-12-08:
// wording adapted to macOS (menu bar instead of notification area, Quit
// instead of Exit, Mac hotkeys) and new text added for macOS permissions.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public enum Language: String, CaseIterable, Sendable {
    case english = "en"
    case dutch = "nl"

    /// Picks Dutch when the user's first preferred language is Dutch, else English.
    public static func preferred(from preferredLanguages: [String] = Locale.preferredLanguages) -> Language {
        guard let first = preferredLanguages.first?.lowercased() else { return .english }
        return first.hasPrefix("nl") ? .dutch : .english
    }
}

/// Every piece of UI text. `%@` marks where a value (usually the app name) goes.
public enum L10nKey: String, CaseIterable, Sendable {
    // Menu bar menu
    case menuOpen, menuSettings, menuIntroduction, menuAbout, menuPause, menuQuit, menuPermissions
    case menuUpdateTo, menuCheckForUpdates, menuUpdating
    case tooltipPaused
    // Setup window
    case setupApps, setupWindows, add, remove, allOtherApps, allOtherWindows
    case addConfirm, enableTransparency, alwaysOnTop, alwaysOnTopHelp, transparencyGroup
    case activeWindow, inactiveWindows, transparent, opaque, separateInactiveValue
    case ok, cancel, apply, close
    case windowRuleType, windowRuleTitle
    // Add app sheet
    case addAppTitle, runningApps, columnName, columnBundleID, appIdentifierLabel, browse, selectProgram
    // Add window sheet
    case addWindowTitle, visibleWindows, columnType, columnTitle, matchLabel, matchWindowType, matchTitleContains, valueLabel
    // Settings window
    case settingsTitle, settingLaunchAtLogin, settingDisableUpdateCheck, settingSkipWelcome
    case settingAllowFullTransparency, settingEnableHotkeys, settingDisableHotkeyAutosave, settingRestoreOnPause
    case hotkeysHeading, hotkeysActiveWindowIntro, hotkeysAlwaysOnTop
    case hotkeysForegroundHeading, hotkeysToggle, hotkeysIncrease, hotkeysReduce
    case hotkeysBackgroundHeading
    // Welcome window
    case welcomeTitle, welcomeText, setupAppsButton, openSettingsButton, doNotShowAgain
    case permissionsHeading, permissionScreenRecording, permissionAccessibility
    case permissionGranted, permissionNotGranted, permissionGrant, permissionsExplanation
    case permissionStaleHint, permissionRepair, permissionRepairTitle, permissionRepairText
    case permissionRepairDone, permissionRepairFailed
    // About panel
    case aboutBasedOn, aboutLicense, aboutOriginalCopyright, aboutModified, aboutSource, aboutSourceURL
    case aboutNoWarranty, aboutIdea, aboutViewLicense
    // Update dialog
    case updateAvailableTitle, updateAvailableText, updateHomebrewNote, updateNow, updateLater
    case updateUpToDateTitle, updateUpToDateText, updateCheckFailed, updateChecksumFailed
    case updateFailedTitle, updateFailedText, updateOpenReleasePage, updateShowDownload
    case updateRelaunchFailedTitle, updateRelaunchFailedText
    case updateDetailNotWritable, updateDetailWrongApp, updateDetailMountFailed, updateDetailReplaceFailed
    // Errors
    case errorTitle, errorSaveSettings, errorCorruptSettings, errorLoginItem, errorLoginItemApproval
}

public enum L10n {
    /// The language used by the running app.
    nonisolated(unsafe) public static var language: Language = .preferred()

    public static func string(_ key: L10nKey, _ language: Language) -> String {
        table(for: language)[key] ?? english[key] ?? key.rawValue
    }

    public static func string(_ key: L10nKey) -> String {
        string(key, language)
    }

    /// Text with `%@` replaced by `argument` (usually the app name).
    public static func format(_ key: L10nKey, _ argument: String, _ language: Language? = nil) -> String {
        string(key, language ?? self.language).replacingOccurrences(of: "%@", with: argument)
    }

    public static func table(for language: Language) -> [L10nKey: String] {
        switch language {
        case .english: return english
        case .dutch: return dutch
        }
    }

    static let english: [L10nKey: String] = [
        .menuOpen: "Open…",
        .menuSettings: "Settings…",
        .menuIntroduction: "Introduction…",
        .menuAbout: "About %@",
        .menuPause: "Pause",
        .menuQuit: "Quit %@",
        .menuPermissions: "Grant Permissions…",
        .menuUpdateTo: "Update to %@…",
        .menuCheckForUpdates: "Check for Updates…",
        .menuUpdating: "Updating…",
        .tooltipPaused: "%@ - Paused",

        .setupApps: "Apps",
        .setupWindows: "Windows",
        .add: "Add…",
        .remove: "Remove",
        .addConfirm: "Add",
        .allOtherApps: "[All other apps]",
        .allOtherWindows: "[All other windows]",
        .enableTransparency: "Enable transparency",
        .alwaysOnTop: "Always on top",
        .alwaysOnTopHelp: "While another app is active, a live copy of the window floats on top. Click it to switch to the window.",
        .transparencyGroup: "Transparency",
        .activeWindow: "Active window",
        .inactiveWindows: "Inactive windows",
        .transparent: "Transparent",
        .opaque: "Opaque",
        .separateInactiveValue: "Separate value for inactive window",
        .ok: "OK",
        .cancel: "Cancel",
        .apply: "Apply",
        .close: "Close",
        .windowRuleType: "Type: %@",
        .windowRuleTitle: "Title contains: %@",

        .addAppTitle: "Add app",
        .runningApps: "Running apps",
        .columnName: "Name",
        .columnBundleID: "Bundle identifier",
        .appIdentifierLabel: "Bundle identifier:",
        .browse: "Browse…",
        .selectProgram: "Select program",

        .addWindowTitle: "Add window",
        .visibleWindows: "Visible window(s)",
        .columnType: "Type",
        .columnTitle: "Title",
        .matchLabel: "Match:",
        .matchWindowType: "Window type",
        .matchTitleContains: "Title contains",
        .valueLabel: "Value:",

        .settingsTitle: "Settings",
        .settingLaunchAtLogin: "Start program when this user logs in",
        .settingDisableUpdateCheck: "Do not check for updates automatically",
        .settingSkipWelcome: "Do not show welcome window on startup",
        .settingAllowFullTransparency: "Allow full transparency",
        .settingEnableHotkeys: "Enable hotkeys",
        .settingDisableHotkeyAutosave: "Disable hotkey auto-save",
        .settingRestoreOnPause: "Restore windows on pause",
        .hotkeysHeading: "Hotkeys:",
        .hotkeysActiveWindowIntro: "For active window and windows of same type as active:",
        .hotkeysAlwaysOnTop: "%@: Enable or disable always on top",
        .hotkeysForegroundHeading: "Foreground windows:",
        .hotkeysToggle: "%@: Enable or disable transparency",
        .hotkeysIncrease: "%@: Increase transparency",
        .hotkeysReduce: "%@: Reduce transparency",
        .hotkeysBackgroundHeading: "Background windows:",

        .welcomeTitle: "Welcome to\n%@",
        .welcomeText: "Click this app's ghost icon in the menu bar or open the app again to set it up.",
        .setupAppsButton: "Setup apps…",
        .openSettingsButton: "Open settings…",
        .doNotShowAgain: "Do not show this window again",
        .permissionsHeading: "Permissions",
        .permissionScreenRecording: "Screen & System Audio Recording",
        .permissionAccessibility: "Accessibility",
        .permissionGranted: "Granted",
        .permissionNotGranted: "Not granted",
        .permissionGrant: "Grant…",
        .permissionsExplanation: "macOS does not let one app change another app's window opacity, so this app draws what is behind a window on top of it. That needs Screen Recording; macOS shows its recording indicator while windows are see-through. Accessibility lets the hotkeys and window rules find the active window. After granting, quit and reopen the app.",
        .permissionStaleHint: "Accessibility is switched on in System Settings but still shows as not granted? macOS may be holding an old entry from an earlier install or update of this app.",
        .permissionRepair: "Repair…",
        .permissionRepairTitle: "Repair the Accessibility permission?",
        .permissionRepairText: "This removes this app's old Accessibility entry (nothing else) and asks macOS for permission again. Switch %@ on when asked, then quit and reopen the app.",
        .permissionRepairDone: "The old entry was removed. Switch %@ on in the window that opens, then reopen the app.",
        .permissionRepairFailed: "Could not repair the permission: %@",

        .aboutBasedOn: "A macOS port of Spooky View %@ for Windows.",
        .aboutLicense: "This application is licensed under the GNU GPL v3.0 or later.",
        .aboutOriginalCopyright: "Spooky View: Copyright (c) 2022 Martijn van Antwerpen.",
        .aboutModified: "Modified for macOS on %@ by the Spooky View for Mac contributors.",
        .aboutSource: "The complete source code of this version is in the Source folder of the disk image.",
        .aboutSourceURL: "Source code: %@",
        .aboutNoWarranty: "This program comes with ABSOLUTELY NO WARRANTY. You may redistribute it under the terms of the GNU GPL v3.0 or later.",
        .aboutIdea: "Based on an idea by Mikey",
        .aboutViewLicense: "View the license",

        .updateAvailableTitle: "Version %@ is available",
        .updateAvailableText: "You have version %@. Update now to download it, check it and install it for you. The app restarts afterwards, and macOS may ask for the Screen Recording and Accessibility permissions again. Updates come from the project’s GitHub releases and are verified by checksum only. The app is not Apple-notarized, so macOS does not re-check updated builds.",
        .updateHomebrewNote: "This copy was installed with Homebrew. Running “brew upgrade --cask spooky-view” also updates it.",
        .updateNow: "Update Now",
        .updateLater: "Later",
        .updateUpToDateTitle: "You’re up to date",
        .updateUpToDateText: "Version %@ is the latest version.",
        .updateCheckFailed: "Could not check for updates. Check your internet connection or try again later.",
        .updateChecksumFailed: "The download did not match its published checksum, so it was not installed. Try again later.",
        .updateFailedTitle: "The update could not be installed automatically",
        .updateFailedText: "Nothing was changed. Download the update from the release page and drag the new app into Applications. Details: %@",
        .updateRelaunchFailedTitle: "Updated to version %@",
        .updateRelaunchFailedText: "The new version is installed, but it could not be reopened automatically. Quit and reopen Spooky View to finish.",
        .updateDetailNotWritable: "The folder that holds this app cannot be changed.",
        .updateDetailWrongApp: "The disk image does not contain the expected app.",
        .updateDetailMountFailed: "The disk image could not be opened.",
        .updateDetailReplaceFailed: "The new app could not be put in place.",
        .updateOpenReleasePage: "Open Release Page",
        .updateShowDownload: "Show Download",

        .errorTitle: "Error",
        .errorSaveSettings: "Could not save settings. Modifications are not stored.",
        .errorCorruptSettings: "The stored settings could not be read. Default settings are used.",
        .errorLoginItem: "Could not change the login item: %@",
        .errorLoginItemApproval: "Opening %@ at login is switched off in macOS. Switch it on in System Settings › General › Login Items.",
    ]

    static let dutch: [L10nKey: String] = [
        .menuOpen: "Openen…",
        .menuSettings: "Instellingen…",
        .menuIntroduction: "Introductie…",
        .menuAbout: "Over %@",
        .menuPause: "Pauzeren",
        .menuQuit: "Stop %@",
        .menuPermissions: "Rechten verlenen…",
        .menuUpdateTo: "Updaten naar %@…",
        .menuCheckForUpdates: "Zoeken naar updates…",
        .menuUpdating: "Bezig met updaten…",
        .tooltipPaused: "%@ - Gepauzeerd",

        .setupApps: "Apps",
        .setupWindows: "Vensters",
        .add: "Toevoegen…",
        .remove: "Verwijderen",
        .addConfirm: "Toevoegen",
        .allOtherApps: "[Alle andere apps]",
        .allOtherWindows: "[Alle andere vensters]",
        .enableTransparency: "Doorzichtigheid inschakelen",
        .alwaysOnTop: "Altijd op voorgrond weergeven",
        .alwaysOnTopHelp: "Terwijl een andere app actief is, zweeft een live kopie van het venster bovenaan. Klik erop om naar het venster te gaan.",
        .transparencyGroup: "Doorzichtigheid",
        .activeWindow: "Actief venster",
        .inactiveWindows: "Inactieve vensters",
        .transparent: "Doorzichtig",
        .opaque: "Ondoorzichtig",
        .separateInactiveValue: "Aparte waarde voor inactief venster",
        .ok: "OK",
        .cancel: "Annuleren",
        .apply: "Toepassen",
        .close: "Sluiten",
        .windowRuleType: "Type: %@",
        .windowRuleTitle: "Titel bevat: %@",

        .addAppTitle: "App toevoegen",
        .runningApps: "Draaiende apps",
        .columnName: "Naam",
        .columnBundleID: "Bundel-ID",
        .appIdentifierLabel: "Bundel-ID:",
        .browse: "Bladeren…",
        .selectProgram: "Selecteer programma",

        .addWindowTitle: "Venster toevoegen",
        .visibleWindows: "Zichtbare vensters",
        .columnType: "Type",
        .columnTitle: "Titel",
        .matchLabel: "Overeenkomst:",
        .matchWindowType: "Venstertype",
        .matchTitleContains: "Titel bevat",
        .valueLabel: "Waarde:",

        .settingsTitle: "Instellingen",
        .settingLaunchAtLogin: "Start programma bij aanmelden",
        .settingDisableUpdateCheck: "Niet automatisch op updates controleren",
        .settingSkipWelcome: "Toon welkomstvenster niet bij opstarten",
        .settingAllowFullTransparency: "Volledig transparant toestaan",
        .settingEnableHotkeys: "Sneltoetsen inschakelen",
        .settingDisableHotkeyAutosave: "Automatisch opslaan met sneltoetsen uitschakelen",
        .settingRestoreOnPause: "Herstel vensters tijdens pauze",
        .hotkeysHeading: "Sneltoetsen:",
        .hotkeysActiveWindowIntro: "Voor actieve venster en vensters van hetzelfde type als het actieve venster:",
        .hotkeysAlwaysOnTop: "%@: Altijd op voorgrond in- of uitschakelen",
        .hotkeysForegroundHeading: "Vensters in voorgrond:",
        .hotkeysToggle: "%@: In- of uitschakelen van doorzichtigheid",
        .hotkeysIncrease: "%@: Doorzichtigheid verhogen",
        .hotkeysReduce: "%@: Doorzichtigheid verlagen",
        .hotkeysBackgroundHeading: "Vensters in achtergrond:",

        .welcomeTitle: "Welkom bij\n%@",
        .welcomeText: "Klik op het spookicoon van deze app in de menubalk of open de app nogmaals om deze in te stellen.",
        .setupAppsButton: "Stel apps in…",
        .openSettingsButton: "Open instellingen…",
        .doNotShowAgain: "Toon dit venster niet opnieuw",
        .permissionsHeading: "Rechten",
        .permissionScreenRecording: "Scherm- en systeemaudio-opname",
        .permissionAccessibility: "Toegankelijkheid",
        .permissionGranted: "Toegestaan",
        .permissionNotGranted: "Niet toegestaan",
        .permissionGrant: "Toestaan…",
        .permissionsExplanation: "macOS laat een app de doorzichtigheid van vensters van andere apps niet aanpassen. Daarom tekent deze app wat achter een venster ligt bovenop dat venster. Daarvoor is schermopname nodig; macOS toont zijn opname-indicator zolang vensters doorzichtig zijn. Met toegankelijkheid vinden de sneltoetsen en vensterregels het actieve venster. Stop de app na het toestaan en open hem opnieuw.",
        .permissionStaleHint: "Staat Toegankelijkheid aan in Systeeminstellingen maar blijft het 'Niet toegestaan'? Dan houdt macOS mogelijk een oud item van een eerdere installatie of update van deze app vast.",
        .permissionRepair: "Herstellen…",
        .permissionRepairTitle: "Toegankelijkheid herstellen?",
        .permissionRepairText: "Hiermee wordt alleen het oude Toegankelijkheid-item van deze app verwijderd en vraagt macOS opnieuw om toestemming. Zet %@ aan wanneer erom gevraagd wordt, stop daarna de app en open hem opnieuw.",
        .permissionRepairDone: "Het oude item is verwijderd. Zet %@ aan in het venster dat opent en open de app daarna opnieuw.",
        .permissionRepairFailed: "Kon de toestemming niet herstellen: %@",

        .aboutBasedOn: "Een macOS-versie van Spooky View %@ voor Windows.",
        .aboutLicense: "Deze toepassing valt onder de GNU GPL v3.0-licentie of hoger.",
        .aboutOriginalCopyright: "Spooky View: Copyright (c) 2022 Martijn van Antwerpen.",
        .aboutModified: "Aangepast voor macOS op %@ door de bijdragers van Spooky View for Mac.",
        .aboutSource: "De volledige broncode van deze versie staat in de map Source van de schijfkopie.",
        .aboutSourceURL: "Broncode: %@",
        .aboutNoWarranty: "Dit programma wordt geleverd ZONDER ENIGE GARANTIE. U mag het verder verspreiden onder de voorwaarden van de GNU GPL v3.0 of hoger.",
        .aboutIdea: "Gebaseerd op een idee van Mikey",
        .aboutViewLicense: "Bekijk de licentie",

        .updateAvailableTitle: "Versie %@ is beschikbaar",
        .updateAvailableText: "Je hebt versie %@. Kies Nu updaten om de update te downloaden, te controleren en te installeren. Daarna start de app opnieuw op en vraagt macOS misschien opnieuw om de rechten voor schermopname en toegankelijkheid. Updates komen van de GitHub-releases van het project en worden alleen met een controlesom gecontroleerd. De app is niet door Apple genotariseerd, dus macOS controleert bijgewerkte versies niet opnieuw.",
        .updateHomebrewNote: "Deze kopie is met Homebrew geïnstalleerd. “brew upgrade --cask spooky-view” werkt hem ook bij.",
        .updateNow: "Nu updaten",
        .updateLater: "Later",
        .updateUpToDateTitle: "Je hebt de nieuwste versie",
        .updateUpToDateText: "Versie %@ is de nieuwste versie.",
        .updateCheckFailed: "Kon niet op updates controleren. Controleer je internetverbinding of probeer het later opnieuw.",
        .updateChecksumFailed: "De download kwam niet overeen met de gepubliceerde controlesom en is niet geïnstalleerd. Probeer het later opnieuw.",
        .updateFailedTitle: "De update kon niet automatisch worden geïnstalleerd",
        .updateFailedText: "Er is niets gewijzigd. Download de update van de releasepagina en sleep de nieuwe app naar Programma’s. Details: %@",
        .updateRelaunchFailedTitle: "Bijgewerkt naar versie %@",
        .updateRelaunchFailedText: "De nieuwe versie is geïnstalleerd, maar kon niet automatisch opnieuw worden geopend. Sluit Spooky View af en open het opnieuw om af te ronden.",
        .updateDetailNotWritable: "De map met deze app kan niet worden gewijzigd.",
        .updateDetailWrongApp: "De schijfkopie bevat niet de verwachte app.",
        .updateDetailMountFailed: "De schijfkopie kon niet worden geopend.",
        .updateDetailReplaceFailed: "De nieuwe app kon niet op zijn plaats worden gezet.",
        .updateOpenReleasePage: "Releasepagina openen",
        .updateShowDownload: "Download tonen",

        .errorTitle: "Fout",
        .errorSaveSettings: "Kon instellingen niet opslaan. Wijzigingen zijn niet opgeslagen.",
        .errorCorruptSettings: "De opgeslagen instellingen konden niet worden gelezen. Standaardinstellingen worden gebruikt.",
        .errorLoginItem: "Kon het inloggen-onderdeel niet aanpassen: %@",
        .errorLoginItemApproval: "Het openen van %@ bij het inloggen is uitgeschakeld in macOS. Schakel het in bij Systeeminstellingen › Algemeen › Inloggen.",
    ]
}
