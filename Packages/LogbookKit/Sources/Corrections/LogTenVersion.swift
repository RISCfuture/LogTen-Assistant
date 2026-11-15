public import Foundation

/**
 The LogTen release the import was validated against, and the check that compares it with the
 installed one.

 A different build isn't an error: the import may well behave the same. It is reported as a
 ``PreflightWarning`` so the reviewer knows the fixes weren't validated against that build.
 */
public enum LogTenVersion {
  /// The marketing version of LogTen Pro the import was validated against.
  public static let validatedVersion = "2026.5.0"

  /// The `CFBundleVersion` of the LogTen Pro build the import was validated against.
  public static let validatedBuild = "16709"

  /// LogTen installed in `/Applications`.
  public static let defaultApplicationURL = URL(
    filePath: "/Applications/LogTen.app",
    directoryHint: .isDirectory
  )

  /**
   Reads the `CFBundleVersion` of an installed LogTen.

   - Parameter applicationURL: LogTen's application bundle.
   - Returns: The build, or `nil` if the bundle or its version can't be read.
   */
  public static func installedBuild(at applicationURL: URL = defaultApplicationURL) -> String? {
    Bundle(url: applicationURL)?.object(forInfoDictionaryKey: "CFBundleVersion") as? String
  }

  /**
   Compares an installed build with the validated one.

   - Parameter installedBuild: The installed LogTen's `CFBundleVersion`, or `nil` if unknown.
   - Returns: A warning when the builds differ, `nil` when they match or the installed build
     isn't known.
   */
  public static func warning(installedBuild: String?) -> PreflightWarning? {
    guard let installedBuild, installedBuild != validatedBuild else { return nil }
    return .logTenBuildDiffers(installed: installedBuild, validated: validatedBuild)
  }
}
