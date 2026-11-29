#!/usr/bin/env python3
"""Reproducible generator for CreatorStudio.xcodeproj.

The project uses Xcode 16+ file-system synchronized groups (objectVersion 77),
so new Swift files inside `CreatorStudio/` or `Tests/CreatorStudioTests/` are
picked up automatically without regenerating the project. Re-run this script
only when targets, build settings or package references change.

Usage:
    python3 Scripts/generate_xcodeproj.py           # write project
    python3 Scripts/generate_xcodeproj.py --check   # fail if committed project differs
"""
from __future__ import annotations

import hashlib
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT_DIR = ROOT / "CreatorStudio.xcodeproj"
APP = "CreatorStudio"
TESTS = "CreatorStudioTests"
CORE_PACKAGE_PATH = "Packages/CreatorStudioCore"
CORE_PRODUCT = "CreatorStudioCore"
# Official TikTok OpenSDK (Share Kit) – https://github.com/tiktok/tiktok-opensdk-ios
TIKTOK_PACKAGE_URL = "https://github.com/tiktok/tiktok-opensdk-ios"
TIKTOK_MIN_VERSION = "2.5.0"
TIKTOK_PRODUCTS = ["TikTokOpenSDKCore", "TikTokOpenShareSDK"]
DEPLOYMENT_TARGET = "18.0"
MARKETING_VERSION = "0.4.0"
BUILD_NUMBER = "3"


def oid(name: str) -> str:
    """Deterministic 24-hex-char object identifier."""
    return hashlib.md5(f"boketta-creator-studio::{name}".encode()).hexdigest()[:24].upper()


IDS = {k: oid(k) for k in [
    "project", "mainGroup", "productsGroup", "configsGroup", "appGroup", "testsGroup",
    "appTarget", "testsTarget", "appProduct", "testsProduct", "xcconfig",
    "appSources", "appFrameworks", "appResources",
    "testsSources", "testsFrameworks", "testsResources",
    "appExceptions", "testsDependency", "testsProxy",
    "corePackage", "coreProductDep", "coreBuildFile",
    "tiktokPackage", "tiktokCoreDep", "tiktokShareDep", "tiktokCoreBuildFile", "tiktokShareBuildFile",
    "projectConfigList", "projectDebug", "projectRelease",
    "appConfigList", "appDebug", "appRelease",
    "testsConfigList", "testsDebug", "testsRelease",
]}


def settings_block(settings: dict[str, object], indent: str = "\t\t\t\t") -> str:
    lines = []
    for key in sorted(settings):
        value = settings[key]
        if isinstance(value, list):
            inner = "".join(f"{indent}\t{quote(v)},\n" for v in value)
            lines.append(f"{indent}{key} = (\n{inner}{indent});\n")
        else:
            lines.append(f"{indent}{key} = {quote(value)};\n")
    return "".join(lines)


def quote(value: object) -> str:
    s = str(value)
    if s and all(c.isalnum() or c in "._/" for c in s) and not s[0].isdigit() or s.isdigit():
        return s
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


COMMON_PROJECT = {
    "ALWAYS_SEARCH_USER_PATHS": "NO",
    "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS": "YES",
    "CLANG_ANALYZER_NONNULL": "YES",
    "CLANG_CXX_LANGUAGE_STANDARD": "gnu++20",
    "CLANG_ENABLE_MODULES": "YES",
    "CLANG_ENABLE_OBJC_ARC": "YES",
    "CLANG_WARN_BOOL_CONVERSION": "YES",
    "CLANG_WARN_DOCUMENTATION_COMMENTS": "YES",
    "CLANG_WARN_INFINITE_RECURSION": "YES",
    "CLANG_WARN_SUSPICIOUS_MOVE": "YES",
    "CLANG_WARN_UNREACHABLE_CODE": "YES",
    "COPY_PHASE_STRIP": "NO",
    "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
    "GCC_C_LANGUAGE_STANDARD": "gnu17",
    "GCC_NO_COMMON_BLOCKS": "YES",
    "GCC_WARN_UNUSED_VARIABLE": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": DEPLOYMENT_TARGET,
    "LOCALIZATION_PREFERS_STRING_CATALOGS": "YES",
    "MTL_FAST_MATH": "YES",
    "SDKROOT": "iphoneos",
    "SWIFT_VERSION": "5.0",
}

PROJECT_DEBUG = {
    **COMMON_PROJECT,
    "DEBUG_INFORMATION_FORMAT": "dwarf",
    "ENABLE_TESTABILITY": "YES",
    "GCC_DYNAMIC_NO_PIC": "NO",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "GCC_PREPROCESSOR_DEFINITIONS": ["DEBUG=1", "$(inherited)"],
    "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE",
    "ONLY_ACTIVE_ARCH": "YES",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG $(inherited)",
    "SWIFT_OPTIMIZATION_LEVEL": "-Onone",
}

PROJECT_RELEASE = {
    **COMMON_PROJECT,
    "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym",
    "ENABLE_NS_ASSERTIONS": "NO",
    "MTL_ENABLE_DEBUG_INFO": "NO",
    "SWIFT_COMPILATION_MODE": "wholemodule",
    "VALIDATE_PRODUCT": "YES",
}

APP_SETTINGS = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": BUILD_NUMBER,
    "ENABLE_PREVIEWS": "YES",
    "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_FILE": f"{APP}/Info.plist",
    "INFOPLIST_KEY_CFBundleDisplayName": "Creator Studio",
    "INFOPLIST_KEY_LSApplicationCategoryType": "public.app-category.productivity",
    "INFOPLIST_KEY_NSLocalNetworkUsageDescription": "Creator Studio verbindet sich auf Wunsch mit deinem privaten Mac-Media-Service im lokalen Netzwerk.",
    "INFOPLIST_KEY_NSPhotoLibraryAddUsageDescription": "Creator Studio speichert heruntergeladene und bearbeitete Medien auf deinen Wunsch in deiner Fotomediathek – auch für die Übergabe an TikTok.",
    "INFOPLIST_KEY_NSSpeechRecognitionUsageDescription": "Creator Studio erstellt auf deinen Wunsch Transkripte und Untertitel aus deinen Videos – möglichst direkt auf dem Gerät.",
    "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
    "INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents": "YES",
    "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
    "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad": "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight",
    "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone": "UIInterfaceOrientationPortrait",
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
    "MARKETING_VERSION": MARKETING_VERSION,
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
    "SUPPORTS_MACCATALYST": "NO",
    "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD": "NO",
    "SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD": "NO",
    "SWIFT_EMIT_LOC_STRINGS": "YES",
    "SWIFT_STRICT_CONCURRENCY": "minimal",
    "TARGETED_DEVICE_FAMILY": "1,2",
}

TEST_SETTINGS = {
    "BUNDLE_LOADER": "$(TEST_HOST)",
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": BUILD_NUMBER,
    "GENERATE_INFOPLIST_FILE": "YES",
    "MARKETING_VERSION": MARKETING_VERSION,
    "PRODUCT_BUNDLE_IDENTIFIER": "$(BUNDLE_ID_PREFIX).creatorstudio.tests",
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
    "SWIFT_EMIT_LOC_STRINGS": "NO",
    "SWIFT_STRICT_CONCURRENCY": "minimal",
    "TARGETED_DEVICE_FAMILY": "1,2",
    "TEST_HOST": f"$(BUILT_PRODUCTS_DIR)/{APP}.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/{APP}",
}


def build_config(key: str, name: str, settings: dict, base_ref: str | None = None) -> str:
    base = f"\t\t\tbaseConfigurationReference = {IDS['xcconfig']} /* CreatorStudio.xcconfig */;\n" if base_ref else ""
    return (
        f"\t\t{IDS[key]} /* {name} */ = {{\n"
        f"\t\t\tisa = XCBuildConfiguration;\n"
        f"{base}"
        f"\t\t\tbuildSettings = {{\n{settings_block(settings)}\t\t\t}};\n"
        f"\t\t\tname = {name};\n"
        f"\t\t}};\n"
    )


def config_list(key: str, comment: str, debug: str, release: str) -> str:
    return (
        f"\t\t{IDS[key]} /* {comment} */ = {{\n"
        f"\t\t\tisa = XCConfigurationList;\n"
        f"\t\t\tbuildConfigurations = (\n"
        f"\t\t\t\t{IDS[debug]} /* Debug */,\n"
        f"\t\t\t\t{IDS[release]} /* Release */,\n"
        f"\t\t\t);\n"
        f"\t\t\tdefaultConfigurationIsVisible = 0;\n"
        f"\t\t\tdefaultConfigurationName = Release;\n"
        f"\t\t}};\n"
    )


def phase(key: str, isa: str, name: str, files: list[str] | None = None) -> str:
    body = "".join(f"\t\t\t\t{f},\n" for f in (files or []))
    return (
        f"\t\t{IDS[key]} /* {name} */ = {{\n"
        f"\t\t\tisa = {isa};\n"
        f"\t\t\tbuildActionMask = 2147483647;\n"
        f"\t\t\tfiles = (\n{body}\t\t\t);\n"
        f"\t\t\trunOnlyForDeploymentPostprocessing = 0;\n"
        f"\t\t}};\n"
    )


def pbxproj() -> str:
    i = IDS
    out = []
    out.append("// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 77;\n\tobjects = {\n\n")

    out.append("/* Begin PBXBuildFile section */\n")
    out.append(f"\t\t{i['coreBuildFile']} /* {CORE_PRODUCT} in Frameworks */ = {{isa = PBXBuildFile; productRef = {i['coreProductDep']} /* {CORE_PRODUCT} */; }};\n")
    out.append(f"\t\t{i['tiktokCoreBuildFile']} /* TikTokOpenSDKCore in Frameworks */ = {{isa = PBXBuildFile; productRef = {i['tiktokCoreDep']} /* TikTokOpenSDKCore */; }};\n")
    out.append(f"\t\t{i['tiktokShareBuildFile']} /* TikTokOpenShareSDK in Frameworks */ = {{isa = PBXBuildFile; productRef = {i['tiktokShareDep']} /* TikTokOpenShareSDK */; }};\n")
    out.append("/* End PBXBuildFile section */\n\n")

    out.append("/* Begin PBXContainerItemProxy section */\n")
    out.append(
        f"\t\t{i['testsProxy']} /* PBXContainerItemProxy */ = {{\n"
        f"\t\t\tisa = PBXContainerItemProxy;\n"
        f"\t\t\tcontainerPortal = {i['project']} /* Project object */;\n"
        f"\t\t\tproxyType = 1;\n"
        f"\t\t\tremoteGlobalIDString = {i['appTarget']};\n"
        f"\t\t\tremoteInfo = {APP};\n"
        f"\t\t}};\n"
    )
    out.append("/* End PBXContainerItemProxy section */\n\n")

    out.append("/* Begin PBXFileReference section */\n")
    out.append(f"\t\t{i['appProduct']} /* {APP}.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {APP}.app; sourceTree = BUILT_PRODUCTS_DIR; }};\n")
    out.append(f"\t\t{i['testsProduct']} /* {TESTS}.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = {TESTS}.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};\n")
    out.append(f"\t\t{i['xcconfig']} /* CreatorStudio.xcconfig */ = {{isa = PBXFileReference; lastKnownFileType = text.xcconfig; path = CreatorStudio.xcconfig; sourceTree = \"<group>\"; }};\n")
    out.append("/* End PBXFileReference section */\n\n")

    out.append("/* Begin PBXFileSystemSynchronizedBuildFileExceptionSet section */\n")
    out.append(
        f"\t\t{i['appExceptions']} /* Exceptions for \"{APP}\" folder in \"{APP}\" target */ = {{\n"
        f"\t\t\tisa = PBXFileSystemSynchronizedBuildFileExceptionSet;\n"
        f"\t\t\tmembershipExceptions = (\n"
        f"\t\t\t\tInfo.plist,\n"
        f"\t\t\t);\n"
        f"\t\t\ttarget = {i['appTarget']} /* {APP} */;\n"
        f"\t\t}};\n"
    )
    out.append("/* End PBXFileSystemSynchronizedBuildFileExceptionSet section */\n\n")

    out.append("/* Begin PBXFileSystemSynchronizedRootGroup section */\n")
    out.append(
        f"\t\t{i['appGroup']} /* {APP} */ = {{\n"
        f"\t\t\tisa = PBXFileSystemSynchronizedRootGroup;\n"
        f"\t\t\texceptions = (\n"
        f"\t\t\t\t{i['appExceptions']} /* Exceptions for \"{APP}\" folder in \"{APP}\" target */,\n"
        f"\t\t\t);\n"
        f"\t\t\tpath = {APP};\n"
        f"\t\t\tsourceTree = \"<group>\";\n"
        f"\t\t}};\n"
    )
    out.append(
        f"\t\t{i['testsGroup']} /* {TESTS} */ = {{\n"
        f"\t\t\tisa = PBXFileSystemSynchronizedRootGroup;\n"
        f"\t\t\tpath = Tests/{TESTS};\n"
        f"\t\t\tsourceTree = \"<group>\";\n"
        f"\t\t}};\n"
    )
    out.append("/* End PBXFileSystemSynchronizedRootGroup section */\n\n")

    out.append("/* Begin PBXFrameworksBuildPhase section */\n")
    out.append(phase("appFrameworks", "PBXFrameworksBuildPhase", "Frameworks", [
        f"{i['coreBuildFile']} /* {CORE_PRODUCT} in Frameworks */",
        f"{i['tiktokCoreBuildFile']} /* TikTokOpenSDKCore in Frameworks */",
        f"{i['tiktokShareBuildFile']} /* TikTokOpenShareSDK in Frameworks */",
    ]))
    out.append(phase("testsFrameworks", "PBXFrameworksBuildPhase", "Frameworks"))
    out.append("/* End PBXFrameworksBuildPhase section */\n\n")

    out.append("/* Begin PBXGroup section */\n")
    out.append(
        f"\t\t{i['mainGroup']} = {{\n"
        f"\t\t\tisa = PBXGroup;\n"
        f"\t\t\tchildren = (\n"
        f"\t\t\t\t{i['appGroup']} /* {APP} */,\n"
        f"\t\t\t\t{i['testsGroup']} /* {TESTS} */,\n"
        f"\t\t\t\t{i['configsGroup']} /* Configs */,\n"
        f"\t\t\t\t{i['productsGroup']} /* Products */,\n"
        f"\t\t\t);\n"
        f"\t\t\tsourceTree = \"<group>\";\n"
        f"\t\t}};\n"
    )
    out.append(
        f"\t\t{i['configsGroup']} /* Configs */ = {{\n"
        f"\t\t\tisa = PBXGroup;\n"
        f"\t\t\tchildren = (\n"
        f"\t\t\t\t{i['xcconfig']} /* CreatorStudio.xcconfig */,\n"
        f"\t\t\t);\n"
        f"\t\t\tpath = Configs;\n"
        f"\t\t\tsourceTree = \"<group>\";\n"
        f"\t\t}};\n"
    )
    out.append(
        f"\t\t{i['productsGroup']} /* Products */ = {{\n"
        f"\t\t\tisa = PBXGroup;\n"
        f"\t\t\tchildren = (\n"
        f"\t\t\t\t{i['appProduct']} /* {APP}.app */,\n"
        f"\t\t\t\t{i['testsProduct']} /* {TESTS}.xctest */,\n"
        f"\t\t\t);\n"
        f"\t\t\tname = Products;\n"
        f"\t\t\tsourceTree = \"<group>\";\n"
        f"\t\t}};\n"
    )
    out.append("/* End PBXGroup section */\n\n")

    out.append("/* Begin PBXNativeTarget section */\n")
    out.append(
        f"\t\t{i['appTarget']} /* {APP} */ = {{\n"
        f"\t\t\tisa = PBXNativeTarget;\n"
        f"\t\t\tbuildConfigurationList = {i['appConfigList']} /* Build configuration list for PBXNativeTarget \"{APP}\" */;\n"
        f"\t\t\tbuildPhases = (\n"
        f"\t\t\t\t{i['appSources']} /* Sources */,\n"
        f"\t\t\t\t{i['appFrameworks']} /* Frameworks */,\n"
        f"\t\t\t\t{i['appResources']} /* Resources */,\n"
        f"\t\t\t);\n"
        f"\t\t\tbuildRules = (\n\t\t\t);\n"
        f"\t\t\tdependencies = (\n\t\t\t);\n"
        f"\t\t\tfileSystemSynchronizedGroups = (\n"
        f"\t\t\t\t{i['appGroup']} /* {APP} */,\n"
        f"\t\t\t);\n"
        f"\t\t\tname = {APP};\n"
        f"\t\t\tpackageProductDependencies = (\n"
        f"\t\t\t\t{i['coreProductDep']} /* {CORE_PRODUCT} */,\n"
        f"\t\t\t\t{i['tiktokCoreDep']} /* TikTokOpenSDKCore */,\n"
        f"\t\t\t\t{i['tiktokShareDep']} /* TikTokOpenShareSDK */,\n"
        f"\t\t\t);\n"
        f"\t\t\tproductName = {APP};\n"
        f"\t\t\tproductReference = {i['appProduct']} /* {APP}.app */;\n"
        f"\t\t\tproductType = \"com.apple.product-type.application\";\n"
        f"\t\t}};\n"
    )
    out.append(
        f"\t\t{i['testsTarget']} /* {TESTS} */ = {{\n"
        f"\t\t\tisa = PBXNativeTarget;\n"
        f"\t\t\tbuildConfigurationList = {i['testsConfigList']} /* Build configuration list for PBXNativeTarget \"{TESTS}\" */;\n"
        f"\t\t\tbuildPhases = (\n"
        f"\t\t\t\t{i['testsSources']} /* Sources */,\n"
        f"\t\t\t\t{i['testsFrameworks']} /* Frameworks */,\n"
        f"\t\t\t\t{i['testsResources']} /* Resources */,\n"
        f"\t\t\t);\n"
        f"\t\t\tbuildRules = (\n\t\t\t);\n"
        f"\t\t\tdependencies = (\n"
        f"\t\t\t\t{i['testsDependency']} /* PBXTargetDependency */,\n"
        f"\t\t\t);\n"
        f"\t\t\tfileSystemSynchronizedGroups = (\n"
        f"\t\t\t\t{i['testsGroup']} /* {TESTS} */,\n"
        f"\t\t\t);\n"
        f"\t\t\tname = {TESTS};\n"
        f"\t\t\tpackageProductDependencies = (\n\t\t\t);\n"
        f"\t\t\tproductName = {TESTS};\n"
        f"\t\t\tproductReference = {i['testsProduct']} /* {TESTS}.xctest */;\n"
        f"\t\t\tproductType = \"com.apple.product-type.bundle.unit-test\";\n"
        f"\t\t}};\n"
    )
    out.append("/* End PBXNativeTarget section */\n\n")

    out.append("/* Begin PBXProject section */\n")
    out.append(
        f"\t\t{i['project']} /* Project object */ = {{\n"
        f"\t\t\tisa = PBXProject;\n"
        f"\t\t\tattributes = {{\n"
        f"\t\t\t\tBuildIndependentTargetsInParallel = 1;\n"
        f"\t\t\t\tLastSwiftUpdateCheck = 1600;\n"
        f"\t\t\t\tLastUpgradeCheck = 1600;\n"
        f"\t\t\t\tTargetAttributes = {{\n"
        f"\t\t\t\t\t{i['appTarget']} = {{\n"
        f"\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;\n"
        f"\t\t\t\t\t}};\n"
        f"\t\t\t\t\t{i['testsTarget']} = {{\n"
        f"\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;\n"
        f"\t\t\t\t\t\tTestTargetID = {i['appTarget']};\n"
        f"\t\t\t\t\t}};\n"
        f"\t\t\t\t}};\n"
        f"\t\t\t}};\n"
        f"\t\t\tbuildConfigurationList = {i['projectConfigList']} /* Build configuration list for PBXProject \"{APP}\" */;\n"
        f"\t\t\tdevelopmentRegion = de;\n"
        f"\t\t\thasScannedForEncodings = 0;\n"
        f"\t\t\tknownRegions = (\n\t\t\t\tde,\n\t\t\t\ten,\n\t\t\t\tBase,\n\t\t\t);\n"
        f"\t\t\tmainGroup = {i['mainGroup']};\n"
        f"\t\t\tminimizedProjectReferenceProxies = 1;\n"
        f"\t\t\tpackageReferences = (\n"
        f"\t\t\t\t{i['corePackage']} /* XCLocalSwiftPackageReference \"{CORE_PACKAGE_PATH}\" */,\n"
        f"\t\t\t\t{i['tiktokPackage']} /* XCRemoteSwiftPackageReference \"tiktok-opensdk-ios\" */,\n"
        f"\t\t\t);\n"
        f"\t\t\tpreferredProjectObjectVersion = 77;\n"
        f"\t\t\tproductRefGroup = {i['productsGroup']} /* Products */;\n"
        f"\t\t\tprojectDirPath = \"\";\n"
        f"\t\t\tprojectRoot = \"\";\n"
        f"\t\t\ttargets = (\n"
        f"\t\t\t\t{i['appTarget']} /* {APP} */,\n"
        f"\t\t\t\t{i['testsTarget']} /* {TESTS} */,\n"
        f"\t\t\t);\n"
        f"\t\t}};\n"
    )
    out.append("/* End PBXProject section */\n\n")

    out.append("/* Begin PBXResourcesBuildPhase section */\n")
    out.append(phase("appResources", "PBXResourcesBuildPhase", "Resources"))
    out.append(phase("testsResources", "PBXResourcesBuildPhase", "Resources"))
    out.append("/* End PBXResourcesBuildPhase section */\n\n")

    out.append("/* Begin PBXSourcesBuildPhase section */\n")
    out.append(phase("appSources", "PBXSourcesBuildPhase", "Sources"))
    out.append(phase("testsSources", "PBXSourcesBuildPhase", "Sources"))
    out.append("/* End PBXSourcesBuildPhase section */\n\n")

    out.append("/* Begin PBXTargetDependency section */\n")
    out.append(
        f"\t\t{i['testsDependency']} /* PBXTargetDependency */ = {{\n"
        f"\t\t\tisa = PBXTargetDependency;\n"
        f"\t\t\ttarget = {i['appTarget']} /* {APP} */;\n"
        f"\t\t\ttargetProxy = {i['testsProxy']} /* PBXContainerItemProxy */;\n"
        f"\t\t}};\n"
    )
    out.append("/* End PBXTargetDependency section */\n\n")

    out.append("/* Begin XCBuildConfiguration section */\n")
    out.append(build_config("projectDebug", "Debug", PROJECT_DEBUG))
    out.append(build_config("projectRelease", "Release", PROJECT_RELEASE))
    out.append(build_config("appDebug", "Debug", APP_SETTINGS, base_ref="xcconfig"))
    out.append(build_config("appRelease", "Release", APP_SETTINGS, base_ref="xcconfig"))
    out.append(build_config("testsDebug", "Debug", TEST_SETTINGS, base_ref="xcconfig"))
    out.append(build_config("testsRelease", "Release", TEST_SETTINGS, base_ref="xcconfig"))
    out.append("/* End XCBuildConfiguration section */\n\n")

    out.append("/* Begin XCConfigurationList section */\n")
    out.append(config_list("projectConfigList", f"Build configuration list for PBXProject \"{APP}\"", "projectDebug", "projectRelease"))
    out.append(config_list("appConfigList", f"Build configuration list for PBXNativeTarget \"{APP}\"", "appDebug", "appRelease"))
    out.append(config_list("testsConfigList", f"Build configuration list for PBXNativeTarget \"{TESTS}\"", "testsDebug", "testsRelease"))
    out.append("/* End XCConfigurationList section */\n\n")

    out.append("/* Begin XCLocalSwiftPackageReference section */\n")
    out.append(
        f"\t\t{i['corePackage']} /* XCLocalSwiftPackageReference \"{CORE_PACKAGE_PATH}\" */ = {{\n"
        f"\t\t\tisa = XCLocalSwiftPackageReference;\n"
        f"\t\t\trelativePath = {CORE_PACKAGE_PATH};\n"
        f"\t\t}};\n"
    )
    out.append("/* End XCLocalSwiftPackageReference section */\n\n")

    out.append("/* Begin XCRemoteSwiftPackageReference section */\n")
    out.append(
        f"\t\t{i['tiktokPackage']} /* XCRemoteSwiftPackageReference \"tiktok-opensdk-ios\" */ = {{\n"
        f"\t\t\tisa = XCRemoteSwiftPackageReference;\n"
        f"\t\t\trepositoryURL = \"{TIKTOK_PACKAGE_URL}\";\n"
        f"\t\t\trequirement = {{\n"
        f"\t\t\t\tkind = upToNextMajorVersion;\n"
        f"\t\t\t\tminimumVersion = {TIKTOK_MIN_VERSION};\n"
        f"\t\t\t}};\n"
        f"\t\t}};\n"
    )
    out.append("/* End XCRemoteSwiftPackageReference section */\n\n")

    out.append("/* Begin XCSwiftPackageProductDependency section */\n")
    out.append(
        f"\t\t{i['coreProductDep']} /* {CORE_PRODUCT} */ = {{\n"
        f"\t\t\tisa = XCSwiftPackageProductDependency;\n"
        f"\t\t\tproductName = {CORE_PRODUCT};\n"
        f"\t\t}};\n"
    )
    for key, product in (("tiktokCoreDep", "TikTokOpenSDKCore"), ("tiktokShareDep", "TikTokOpenShareSDK")):
        out.append(
            f"\t\t{i[key]} /* {product} */ = {{\n"
            f"\t\t\tisa = XCSwiftPackageProductDependency;\n"
            f"\t\t\tpackage = {i['tiktokPackage']} /* XCRemoteSwiftPackageReference \"tiktok-opensdk-ios\" */;\n"
            f"\t\t\tproductName = {product};\n"
            f"\t\t}};\n"
        )
    out.append("/* End XCSwiftPackageProductDependency section */\n")

    out.append(f"\t}};\n\trootObject = {i['project']} /* Project object */;\n}}\n")
    return "".join(out)


def buildable(target_key: str, product: str, name: str) -> str:
    return (
        f'            <BuildableReference\n'
        f'               BuildableIdentifier = "primary"\n'
        f'               BlueprintIdentifier = "{IDS[target_key]}"\n'
        f'               BuildableName = "{product}"\n'
        f'               BlueprintName = "{name}"\n'
        f'               ReferencedContainer = "container:{APP}.xcodeproj">\n'
        f'            </BuildableReference>\n'
    )


def scheme() -> str:
    app_ref = buildable("appTarget", f"{APP}.app", APP)
    test_ref = buildable("testsTarget", f"{TESTS}.xctest", TESTS)
    return f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
{app_ref}         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "YES">
      <Testables>
         <TestableReference
            skipped = "NO"
            parallelizable = "NO">
{test_ref}         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
{app_ref}      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
{app_ref}      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
'''


WORKSPACE = '''<?xml version="1.0" encoding="UTF-8"?>
<Workspace
   version = "1.0">
   <FileRef
      location = "self:">
   </FileRef>
</Workspace>
'''


def outputs() -> dict[Path, str]:
    return {
        PROJECT_DIR / "project.pbxproj": pbxproj(),
        PROJECT_DIR / "xcshareddata" / "xcschemes" / f"{APP}.xcscheme": scheme(),
        PROJECT_DIR / "project.xcworkspace" / "contents.xcworkspacedata": WORKSPACE,
    }


def main() -> int:
    check = "--check" in sys.argv
    mismatches = []
    for path, content in outputs().items():
        if check:
            if not path.exists() or path.read_text() != content:
                mismatches.append(str(path.relative_to(ROOT)))
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)
            print(f"wrote {path.relative_to(ROOT)}")
    if mismatches:
        print("Project files differ from generator output:", *mismatches, sep="\n  ")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
