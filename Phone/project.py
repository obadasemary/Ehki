#!/usr/bin/python3
import hashlib
import os
import pathlib
import plistlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
MAC = HERE.parent / "Sources" / "Ehki"
BUNDLE = "com.SamuraiStudios.Ehki"

LOOK = ["InterfaceLanguage", "MarkShape", "ThemeColors", "ThemeName", "ThemeTable"]
APP = [
    "DictationRow", "DownloadTroubleText", "FiveBars", "FixPage", "History", "HistoryPage", "HistoryProblem", "ICloud", "ICloudSettings",
    "LanguageStep", "LevelCanvas", "LookSettings", "MarkView", "ModelUpdate", "NumbersPage", "PrivacySettings", "Segments", "SharedSettings", "Theme",
    "Themes", "ToolUpdate", "Translation", "TranslationAccount", "TranslationWords", "WordStore", "WordsPage",
]


def name(*parts):
    return hashlib.sha256("/".join(parts).encode()).hexdigest()[:24].upper()


class Project:
    def __init__(self):
        self.objects = {}

    def add(self, isa, *parts, **values):
        key = name(isa, *parts)
        self.objects[key] = {"isa": isa, **values}
        return key

    def settings(self, owner, common, debug=None, release=None):
        both = [
            self.add("XCBuildConfiguration", owner, kind, name=kind, buildSettings={**common, **(extra or {})})
            for kind, extra in (("Debug", debug), ("Release", release))
        ]
        return self.add(
            "XCConfigurationList", owner, buildConfigurations=both, defaultConfigurationIsVisible="0", defaultConfigurationName="Release"
        )


def build():
    team = os.environ.get("EHKI_TEAM", "KM569NM77P")
    wants_cloud = os.environ.get("ICLOUD", "0") == "1"
    identity = os.environ.get("EHKI_IDENTITY", "Apple Development")

    def signed(profile):
        value = os.environ.get(profile)
        return {"PROVISIONING_PROFILE_SPECIFIER[sdk=iphoneos*]": value} if value else {}

    project = Project()
    mac = {}
    for file in LOOK + APP:
        if not (MAC / f"{file}.swift").exists():
            sys.exit(f"Missing: Sources/Ehki/{file}.swift")
        mac[file] = project.add(
            "PBXFileReference", file, lastKnownFileType="sourcecode.swift", path=f"../Sources/Ehki/{file}.swift", name=f"{file}.swift",
            sourceTree="<group>",
        )
    folders = {
        folder: project.add("PBXFileSystemSynchronizedRootGroup", folder, path=folder, sourceTree="<group>") for folder in ("App", "Keyboard", "Shared")
    }
    config = project.add(
        "PBXGroup", "Config", name="Config", path="Config", sourceTree="<group>",
        children=[
            project.add("PBXFileReference", "Config", file.name, lastKnownFileType="text.plist.xml", path=file.name, sourceTree="<group>")
            for file in sorted((HERE / "Config").iterdir()) if not file.name.startswith(".")
        ],
    )
    shared = project.add("PBXGroup", "Mac", name="From the Mac app", sourceTree="<group>", children=[mac[file] for file in sorted(mac)])
    app_file = project.add(
        "PBXFileReference", "Ehki.app", explicitFileType="wrapper.application", includeInIndex="0", path="Ehki.app", sourceTree="BUILT_PRODUCTS_DIR"
    )
    keyboard_file = project.add(
        "PBXFileReference", "EhkiKeyboard.appex", explicitFileType="wrapper.app-extension", includeInIndex="0", path="EhkiKeyboard.appex",
        sourceTree="BUILT_PRODUCTS_DIR",
    )
    products = project.add("PBXGroup", "Products", name="Products", sourceTree="<group>", children=[app_file, keyboard_file])
    main = project.add("PBXGroup", "Main", sourceTree="<group>", children=[*folders.values(), shared, config, products])
    package = project.add("XCLocalSwiftPackageReference", "Package", relativePath="..")

    def target(title, product, kind, files, groups, library, resources, values, phases=(), dependencies=()):
        phase = {"buildActionMask": "2147483647", "runOnlyForDeploymentPostprocessing": "0"}
        sources = project.add(
            "PBXSourcesBuildPhase", title, files=[project.add("PBXBuildFile", title, file, fileRef=mac[file]) for file in files], **phase
        )
        linked = project.add("XCSwiftPackageProductDependency", title, package=package, productName=library)
        frameworks = project.add(
            "PBXFrameworksBuildPhase", title, files=[project.add("PBXBuildFile", title, library, productRef=linked)], **phase
        )
        assets = project.add("PBXResourcesBuildPhase", title, files=[], **phase)
        script = project.add(
            "PBXShellScriptBuildPhase", title, name="Words, models and licences", alwaysOutOfDate="1", files=[], inputPaths=[], outputPaths=[],
            shellPath="/bin/bash", shellScript=f'"$SRCROOT/resources.sh" {resources}\n', **phase,
        )
        return project.add(
            "PBXNativeTarget", title, name=title, productName=title, productReference=product, productType=kind,
            buildConfigurationList=project.settings(title, values), buildPhases=[sources, frameworks, assets, script, *phases], buildRules=[],
            dependencies=list(dependencies), fileSystemSynchronizedGroups=[folders[group] for group in groups], packageProductDependencies=[linked],
        )

    keyboard = target(
        "EhkiKeyboard", keyboard_file, "com.apple.product-type.app-extension", LOOK, ("Keyboard", "Shared"), "EhkiForKeyboard", "keyboard",
        {
            "PRODUCT_NAME": "EhkiKeyboard", "PRODUCT_MODULE_NAME": "EhkiKeyboardExtension", "PRODUCT_BUNDLE_IDENTIFIER": f"{BUNDLE}.Keyboard",
            "INFOPLIST_FILE": "Config/Keyboard-Info.plist", "CODE_SIGN_ENTITLEMENTS": "Config/Keyboard.entitlements", "SKIP_INSTALL": "YES",
            "APPLICATION_EXTENSION_API_ONLY": "YES", **signed("EHKI_KEYBOARD_PROFILE"),
            "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"],
        },
    )
    root = name("PBXProject", "Ehki")
    proxy = project.add(
        "PBXContainerItemProxy", "Keyboard", containerPortal=root, proxyType="1", remoteGlobalIDString=keyboard, remoteInfo="EhkiKeyboard"
    )
    embed = project.add(
        "PBXCopyFilesBuildPhase", "Embed", name="Embed the keyboard", buildActionMask="2147483647", dstPath="", dstSubfolderSpec="13",
        runOnlyForDeploymentPostprocessing="0",
        files=[project.add("PBXBuildFile", "Embed", fileRef=keyboard_file, settings={"ATTRIBUTES": ["RemoveHeadersOnCopy"]})],
    )
    app = target(
        "Ehki", app_file, "com.apple.product-type.application", LOOK + APP, ("App", "Shared"), "EhkiForPhone", "app",
        {
            "PRODUCT_NAME": "Ehki", "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE, "INFOPLIST_FILE": "Config/App-Info.plist",
            **signed("EHKI_APP_PROFILE"),
            "CODE_SIGN_ENTITLEMENTS": "Config/App.iCloud.entitlements" if wants_cloud else "Config/App.entitlements",
            "EHKI_CLOUD_CONTAINER": f"iCloud.{BUNDLE}" if wants_cloud else "", "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
            "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
        },
        phases=[embed], dependencies=[project.add("PBXTargetDependency", "Keyboard", target=keyboard, targetProxy=proxy)],
    )
    common = {
        "ALWAYS_SEARCH_USER_PATHS": "NO", "CLANG_ENABLE_MODULES": "YES", "CLANG_ENABLE_OBJC_ARC": "YES", "CODE_SIGN_STYLE": "Manual",
        "CODE_SIGN_IDENTITY[sdk=iphonesimulator*]": "-", "CODE_SIGN_IDENTITY[sdk=iphoneos*]": identity, "COPY_PHASE_STRIP": "NO",
        "CURRENT_PROJECT_VERSION": os.environ.get("EHKI_BUILD", "1"), "DEAD_CODE_STRIPPING": "YES", "DEVELOPMENT_TEAM[sdk=iphoneos*]": team,
        "EHKI_KEYCHAIN_GROUP": f"{team}.{BUNDLE}", "ENABLE_USER_SCRIPT_SANDBOXING": "NO", "EXCLUDED_ARCHS[sdk=iphonesimulator*]": "x86_64",
        "GENERATE_INFOPLIST_FILE": "NO", "IPHONEOS_DEPLOYMENT_TARGET": "26.0",
        "LIBRARY_SEARCH_PATHS[sdk=iphoneos*]": ["$(inherited)", "$(SRCROOT)/../Vendor/tinyasr-ios/iphoneos"],
        "LIBRARY_SEARCH_PATHS[sdk=iphonesimulator*]": ["$(inherited)", "$(SRCROOT)/../Vendor/tinyasr-ios/iphonesimulator"],
        "MARKETING_VERSION": os.environ.get("EHKI_VERSION", "0.1.0"), "OTHER_LDFLAGS": ["$(inherited)", "-ltinyasr"], "SDKROOT": "iphoneos",
        "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator", "SUPPORTS_MACCATALYST": "NO", "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD": "NO",
        "SWIFT_VERSION": "6.0", "TARGETED_DEVICE_FAMILY": "1,2",
    }
    project.objects[root] = {
        "isa": "PBXProject", "attributes": {"BuildIndependentTargetsInParallel": "1"}, "compatibilityVersion": "Xcode 16.0",
        "buildConfigurationList": project.settings(
            "Project", common,
            debug={
                "EHKI_PUSH": "development", "ONLY_ACTIVE_ARCH": "YES", "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG", "SWIFT_OPTIMIZATION_LEVEL": "-Onone",
            },
            release={
                **({"SWIFT_ACTIVE_COMPILATION_CONDITIONS": "EHKI_CHECK"} if os.environ.get("EHKI_CHECK") == "1" else {}), "EHKI_PUSH": os.environ.get("EHKI_PUSH", "production"), "SWIFT_COMPILATION_MODE": "wholemodule", "VALIDATE_PRODUCT": "YES",
            },
        ),
        "developmentRegion": "en", "hasScannedForEncodings": "0", "knownRegions": ["en", "Base"], "mainGroup": main, "packageReferences": [package],
        "productRefGroup": products, "projectDirPath": "", "projectRoot": "", "targets": [app, keyboard],
    }
    return {"archiveVersion": "1", "classes": {}, "objectVersion": "77", "objects": project.objects, "rootObject": root}


if __name__ == "__main__":
    folder = HERE / "Ehki.xcodeproj"
    folder.mkdir(exist_ok=True)
    data = plistlib.dumps(build())
    file = folder / "project.pbxproj"
    if not file.exists() or file.read_bytes() != data:
        file.write_bytes(data)
