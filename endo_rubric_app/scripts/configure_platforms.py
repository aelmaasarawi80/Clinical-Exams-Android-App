"""
Applies MSA Endodontics app label, required camera/photo/internet permissions,
iOS 13.0+ deployment target settings, and iPhone/iPad Web PWA configuration
(manifest, Safari standalone meta tags, and MSA navy/gold home-screen icons).
"""
import json
from pathlib import Path
import re
import struct
import zlib

ROOT = Path(__file__).resolve().parent.parent
IOS_MIN_VERSION = "13.0"


def patch_android_manifest() -> None:
    manifest = ROOT / "android" / "app" / "src" / "main" / "AndroidManifest.xml"
    if not manifest.exists():
        print("AndroidManifest.xml not found; skipping Android patch.")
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


def _write_msa_icon_png(path: Path, size: int) -> None:
    """Generates a crisp MSA Navy (#0B2545) + Gold (#D4A017) medical badge PNG."""
    navy = (0x0B, 0x25, 0x45, 0xFF)
    gold = (0xD4, 0xA0, 0x17, 0xFF)
    white = (0xFF, 0xFF, 0xFF, 0xFF)

    half = size / 2.0
    ring_outer = size * 0.40
    ring_inner = size * 0.34
    cross_arm_half = size * 0.085
    cross_len_half = size * 0.23

    rows = bytearray()
    for y in range(size):
        rows.append(0)  # PNG filter type 0 (None)
        dy = (y + 0.5) - half
        for x in range(size):
            dx = (x + 0.5) - half
            dist = (dx * dx + dy * dy) ** 0.5

            in_cross = (
                (abs(dx) <= cross_arm_half and abs(dy) <= cross_len_half)
                or (abs(dy) <= cross_arm_half and abs(dx) <= cross_len_half)
            )
            in_ring = ring_inner <= dist <= ring_outer

            if in_cross:
                r, g, b, a = gold
            elif in_ring:
                r, g, b, a = white
            else:
                r, g, b, a = navy
            rows.extend((r, g, b, a))

    def _chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + _chunk(b"IHDR", ihdr)
        + _chunk(b"IDAT", zlib.compress(bytes(rows), level=6))
        + _chunk(b"IEND", b"")
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def patch_web_pwa() -> None:
    web_dir = ROOT / "web"
    if not web_dir.exists():
        print("web/ directory not found; skipping Web PWA patch.")
        return

    # 1. Use official MSA Dentistry app icon if present; fallback to generated badge
    icons_dir = web_dir / "icons"
    icons_dir.mkdir(parents=True, exist_ok=True)
    source_icon = ROOT / "assets" / "icon" / "app_icon.png"
    if source_icon.exists():
        icon_bytes = source_icon.read_bytes()
        for name in (
            "Icon-192.png",
            "Icon-512.png",
            "Icon-maskable-192.png",
            "Icon-maskable-512.png",
        ):
            (icons_dir / name).write_bytes(icon_bytes)
        (web_dir / "favicon.png").write_bytes(icon_bytes)
        print(f"Copied official MSA app icon from {source_icon} into web PWA icons")
    else:
        _write_msa_icon_png(icons_dir / "Icon-192.png", 192)
        _write_msa_icon_png(icons_dir / "Icon-512.png", 512)
        _write_msa_icon_png(icons_dir / "Icon-maskable-192.png", 192)
        _write_msa_icon_png(icons_dir / "Icon-maskable-512.png", 512)
        _write_msa_icon_png(web_dir / "favicon.png", 64)

    # 2. Write clean PWA manifest.json
    manifest_data = {
        "name": "MSA Endodontics Clinical Rubric",
        "short_name": "MSA Endo",
        "start_url": ".",
        "display": "standalone",
        "background_color": "#0B2545",
        "theme_color": "#0B2545",
        "description": "MSA University Endodontics Clinical Grading Rubric for Semesters 8, 9 & 10.",
        "orientation": "portrait-primary",
        "prefer_related_applications": False,
        "icons": [
            {
                "src": "icons/Icon-192.png",
                "sizes": "192x192",
                "type": "image/png",
            },
            {
                "src": "icons/Icon-512.png",
                "sizes": "512x512",
                "type": "image/png",
            },
            {
                "src": "icons/Icon-maskable-192.png",
                "sizes": "192x192",
                "type": "image/png",
                "purpose": "maskable",
            },
            {
                "src": "icons/Icon-maskable-512.png",
                "sizes": "512x512",
                "type": "image/png",
                "purpose": "maskable",
            },
        ],
    }
    manifest_path = web_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest_data, indent=2) + "\n", encoding="utf-8")

    # 3. Patch web/index.html for iPhone/iPad Safari Add-to-Home-Screen polish
    index_path = web_dir / "index.html"
    if index_path.exists():
        html = index_path.read_text(encoding="utf-8")
        html = re.sub(r"<title>.*?</title>", "<title>MSA Endo Rubric</title>", html, flags=re.DOTALL)
        html = re.sub(
            r'(<meta\s+name="apple-mobile-web-app-title"\s+content=")[^"]*(")',
            r"\1MSA Endo\2",
            html,
        )
        html = re.sub(
            r'(<meta\s+name="apple-mobile-web-app-status-bar-style"\s+content=")[^"]*(")',
            r"\1black-translucent\2",
            html,
        )
        if 'name="apple-mobile-web-app-capable"' not in html:
            html = html.replace(
                "</head>",
                '  <meta name="apple-mobile-web-app-capable" content="yes">\n</head>',
                1,
            )
        if 'name="theme-color"' not in html:
            html = html.replace(
                "</head>",
                '  <meta name="theme-color" content="#0B2545">\n</head>',
                1,
            )
        if 'name="viewport"' not in html:
            html = html.replace(
                "</head>",
                '  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover">\n</head>',
                1,
            )
        index_path.write_text(html, encoding="utf-8")
        print(f"Updated {index_path}, {manifest_path}, and PWA icons")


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
    patch_web_pwa()
    remove_default_widget_test()
