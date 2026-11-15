import Foundation
import SwiftUI

/// A step of the Logbook Setup sheet, in the order the sheet shows them.
nonisolated enum LogbookSetupStep: Int, WizardStep, Identifiable {
  /// The pilot's certificates, ratings and which person in the logbook is the pilot.
  case pilot
  /// How LogTen's custom fields map to what the checks read.
  case customFields
  /// Settings for each of the logbook's aircraft.
  case aircraft
  /// Places that aren't airports.
  case places
  /// FlySto and the FAA's reference data.
  case dataSources

  var id: Self { self }

  /// The step's name.
  var title: LocalizedStringResource {
    switch self {
      case .pilot: "Pilot"
      case .customFields: "Custom Fields"
      case .aircraft: "Aircraft"
      case .places: "Places"
      case .dataSources: "Data Sources"
    }
  }

  /// What the step asks for, and why it changes the audit.
  var explanation: String {
    switch self {
      case .pilot:
        String(
          localized:
            "Choose which person in your logbook is you, and set your certificate and ratings. Your flight instructor ratings change how instruction flights are checked, so add them even if you rarely teach."
        )
      case .customFields:
        String(
          localized:
            "Some checks read fields you named yourself in LogTen, such as ATP cross-country and night full stops. Confirm which field plays each role."
        )
      case .aircraft:
        String(
          localized:
            "Check each aircraft that other pilots fly, such as a club, rental or shared aircraft. The audit then won’t report their flights in ADS-B data as missing from your logbook. Aircraft you haven’t flown in the last 12 months start checked. You can change other aircraft settings later in Logbook Settings."
        )
      case .places:
        String(
          localized:
            "These places don’t match an airport in the FAA’s data. Check the ones that aren’t airports, such as a private strip or a lake, so the audit stops reporting them."
        )
      case .dataSources:
        String(
          localized:
            "All of this is optional. The audit compares your logbook with FlySto flights and FAA data when it has them, and notes what it lacks."
        )
    }
  }
}
