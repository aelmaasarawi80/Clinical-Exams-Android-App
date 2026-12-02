"""
Applies MSA Endodontics app label, required camera/photo/internet permissions,
and iOS 13.0+ deployment target settings to the generated Android and iOS
platform files.
"""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent.parent
IOS_MIN_VERSION = "13.0"


def patch_android_manifest() -> None:
    manifest = ROOT / "android" / "app" / "src" / "main" / "AndroidManifest.xml"
    if not manifest.exists():
        print("AndroidManifest.xml not found; run `flutter create --platforms=android,ios .` first.")
        return

    text = manifest.read_text(encoding="utf-8")

    # Ensure INTERNET and CAMERA permissions exist before <application
    permissions = [
        '<uses-permission android:name="android.permission.INTERNET"/>',
        '<uses-permission android:name="android.permission.CAMERA"/>',
    ]
    for perm in permissions:
        if perm not in text:
            text = text.replace("<application", f"    {perm}\n    <application", 1)

    # Set clean launcher label
    text = re.sub(
        r'android:label="[^"]*"',
        'android:label="MSA Endo Rubric"',
        text,
        count=1,
    )

    manifest.write_text(text, encoding="utf-8")
    print(f"Updated {manifest}")


def patch_ios_plist() -> None:
    plist = ROOT / "ios" / "Runner" / "Info.plist"
    if not plist.exists():
        print("iOS Info.plist not found; skipping iOS plist patch.")
        return

    text = plist.read_text(encoding="utf-8")

    string_entries = {
        "NSCameraUsageDescription": "Capture clinical case radiographs for the grading rubric.",
        "NSPhotoLibraryUsageDescription": "Select a case radiograph image from your photo library.",
        "NSPhotoLibraryAddUsageDescription": "Save exported case files or radiograph images to your photo library.",
        "NSMicrophoneUsageDescription": "Microphone access is requested by the system camera picker if video is selected.",
    }
    for key, desc in string_entries.items():
        if f"<key>{key}</key>" not in text:
            snippet = f"\t<key>{key}</key>\n\t<string>{desc}</string>\n"
            text = text.replace("</dict>\n</plist>", f"{snippet}</dict>\n</plist>", 1)

    if "<key>ITSAppUsesNonExemptEncryption</key>" not in text:
        snippet = "\t<key>ITSAppUsesNonExemptEncryption</key>\n\t<false/>\n"
        text = text.replace("</dict>\n</plist>", f"{snippet}</dict>\n</plist>", 1)

    for bundle_key in ("CFBundleDisplayName", "CFBundleName"):
        text = re.sub(
            rf"(<key>{bundle_key}</key>\s*<string>)[^<]*(</string>)",
            r"\1MSA Endo Rubric\2",
            text,
        )

    plist.write_text(text, encoding="utf-8")
    print(f"Updated {plist}")


def patch_ios_project() -> None:
    pbxproj = ROOT / "ios" / "Runner.xcodeproj" / "project.pbxproj"
    if not pbxproj.exists():
        print("iOS project.pbxproj not found; skipping iOS project patch.")
        return

    text = pbxproj.read_text(encoding="utf-8")

    def _bump_target(match: re.Match[str]) -> str:
        current = float(match.group(1))
        if current < float(IOS_MIN_VERSION):
            return f"IPHONEOS_DEPLOYMENT_TARGET = {IOS_MIN_VERSION};"
        return match.group(0)

    updated = re.sub(
        r"IPHONEOS_DEPLOYMENT_TARGET\s*=\s*([0-9]+(?:\.[0-9]+)?);",
        _bump_target,
        text,
    )
    if updated != text:
        pbxproj.write_text(updated, encoding="utf-8")
        print(f"Updated deployment target to iOS {IOS_MIN_VERSION} in {pbxproj}")
    else:
        print(f"iOS deployment target already >= {IOS_MIN_VERSION} in {pbxproj}")


def patch_ios_podfile() -> None:
    podfile = ROOT / "ios" / "Podfile"
    if not podfile.exists():
        print("iOS Podfile not found yet; skipping Podfile patch.")
        return

    text = podfile.read_text(encoding="utf-8")

    # Uncomment or update platform :ios line
    if re.search(r"^\s*#?\s*platform\s+:ios", text, flags=re.MULTILINE):
        text = re.sub(
            r"^\s*#?\s*platform\s+:ios,\s*'[^']*'",
            f"platform :ios, '{IOS_MIN_VERSION}'",
            text,
            count=1,
            flags=re.MULTILINE,
        )
    else:
        text = f"platform :ios, '{IOS_MIN_VERSION}'\n" + text

    # Ensure all pods target at least iOS 13.0 inside post_install
    if "IPHONEOS_DEPLOYMENT_TARGET" not in text:
        marker = "flutter_additional_ios_build_settings(target)"
        injection = (
            "flutter_additional_ios_build_settings(target)\n"
            "    target.build_configurations.each do |config|\n"
            f"      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '{IOS_MIN_VERSION}'\n"
            "    end"
        )
        if marker in text:
            text = text.replace(marker, injection, 1)

    podfile.write_text(text, encoding="utf-8")
    print(f"Updated {podfile}")


def remove_default_widget_test() -> None:
    default_test = ROOT / "test" / "widget_test.dart"
    if default_test.exists():
        default_test.unlink()
        print(f"Removed auto-generated {default_test}")


if __name__ == "__main__":
    patch_android_manifest()
    patch_ios_plist()
    patch_ios_project()
    patch_ios_podfile()
    remove_default_widget_test()
