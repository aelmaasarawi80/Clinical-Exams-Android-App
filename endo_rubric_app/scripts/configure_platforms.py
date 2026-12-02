"""
Applies MSA Endodontics app label and required camera/photo/internet permissions
to the generated AndroidManifest.xml and iOS Info.plist files.
"""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent.parent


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
        print("iOS Info.plist not found; skipping iOS patch.")
        return

    text = plist.read_text(encoding="utf-8")

    entries = {
        "NSCameraUsageDescription": "Capture clinical case radiographs for the grading rubric.",
        "NSPhotoLibraryUsageDescription": "Select a case radiograph image from your photo library.",
    }
    for key, desc in entries.items():
        if f"<key>{key}</key>" not in text:
            snippet = f"\t<key>{key}</key>\n\t<string>{desc}</string>\n"
            text = text.replace("</dict>\n</plist>", f"{snippet}</dict>\n</plist>", 1)

    text = re.sub(
        r"(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)",
        r"\1MSA Endo Rubric\2",
        text,
    )
    plist.write_text(text, encoding="utf-8")
    print(f"Updated {plist}")


def remove_default_widget_test() -> None:
    default_test = ROOT / "test" / "widget_test.dart"
    if default_test.exists():
        default_test.unlink()
        print(f"Removed auto-generated {default_test}")


if __name__ == "__main__":
    patch_android_manifest()
    patch_ios_plist()
    remove_default_widget_test()
