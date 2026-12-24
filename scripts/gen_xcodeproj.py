#!/usr/bin/env python3
"""Generate EchoMinutes.xcodeproj (classic pbxproj format, Xcode 15+ compatible).

Usage: python scripts/gen_xcodeproj.py
"""
from __future__ import annotations

import hashlib
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT_NAME = "EchoMinutes"
WIDGET_NAME = "EchoMinutesWidgets"
TESTS_NAME = "EchoMinutesTests"
BUNDLE_ID = "com.echominutes.app"
DEPLOYMENT_TARGET = "17.0"
SWIFT_VERSION = "5.0"

_ids: dict[str, str] = {}


def uid(key: str) -> str:
    if key not in _ids:
        _ids[key] = hashlib.md5(key.encode("utf-8")).hexdigest()[:24].upper()
    return _ids[key]


def q(value: str) -> str:
    safe = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_./")
    if value and all(ch in safe for ch in value):
        return value
    escaped = value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    return f'"{escaped}"'


def fmt(value) -> str:
    if isinstance(value, dict):
        body = "".join(f"{q(str(k))} = {fmt(v)}; " for k, v in value.items())
        return "{ " + body + "}"
    if isinstance(value, (list, tuple)):
        return "(" + ", ".join(fmt(v) for v in value) + ")"
    if isinstance(value, bool):
        return "YES" if value else "NO"
    if isinstance(value, int):
        return str(value)
    return q(str(value))


def swift_files(rel_dir: str) -> list[str]:
    base = ROOT / rel_dir
    if not base.exists():
        return []
    result = []
    for path in sorted(base.rglob("*.swift")):
        result.append(path.relative_to(ROOT).as_posix())
    return result


app_swift = swift_files("EchoMinutes")
shared_swift = swift_files("EchoMinutesShared")
widget_swift = swift_files("EchoMinutesWidgets")
test_swift = swift_files("EchoMinutesTests")

# ---------------------------------------------------------------- object ids
PROJECT = uid("project")
MAIN_GROUP = uid("group:main")
PRODUCTS_GROUP = uid("group:Products")
CONFIG_GROUP = uid("group:Config")
APP_GROUP = uid("group:EchoMinutes")
SHARED_GROUP = uid("group:EchoMinutesShared")
WIDGET_GROUP = uid("group:EchoMinutesWidgets")
TESTS_GROUP = uid("group:EchoMinutesTests")

APP_TARGET = uid("target:app")
WIDGET_TARGET = uid("target:widget")
TESTS_TARGET = uid("target:tests")

APP_PRODUCT = uid("product:app")
WIDGET_PRODUCT = uid("product:widget")
TESTS_PRODUCT = uid("product:tests")

PROJ_CONFIG_LIST = uid("configlist:project")
APP_CONFIG_LIST = uid("configlist:app")
WIDGET_CONFIG_LIST = uid("configlist:widget")
TESTS_CONFIG_LIST = uid("configlist:tests")

PROJ_DEBUG = uid("config:project:debug")
PROJ_RELEASE = uid("config:project:release")
APP_DEBUG = uid("config:app:debug")
APP_RELEASE = uid("config:app:release")
WIDGET_DEBUG = uid("config:widget:debug")
WIDGET_RELEASE = uid("config:widget:release")
TESTS_DEBUG = uid("config:tests:debug")
TESTS_RELEASE = uid("config:tests:release")

APP_SOURCES = uid("phase:app:sources")
APP_FRAMEWORKS = uid("phase:app:frameworks")
APP_RESOURCES = uid("phase:app:resources")
APP_EMBED = uid("phase:app:embed")
WIDGET_SOURCES = uid("phase:widget:sources")
WIDGET_FRAMEWORKS = uid("phase:widget:frameworks")
WIDGET_RESOURCES = uid("phase:widget:resources")
TESTS_SOURCES = uid("phase:tests:sources")
TESTS_FRAMEWORKS = uid("phase:tests:frameworks")
TESTS_RESOURCES = uid("phase:tests:resources")

APP_DEP_WIDGET = uid("dep:app->widget")
TESTS_DEP_APP = uid("dep:tests->app")
PROXY_WIDGET = uid("proxy:widget")
PROXY_APP = uid("proxy:app")

SECRETS_REF = uid("fileref:Config/Secrets.xcconfig")

# ---------------------------------------------------------------- file refs
file_refs: dict[str, str] = {}


def file_ref(rel_path: str, file_type: str) -> str:
    if rel_path in file_refs:
        return file_refs[rel_path]
    key = f"fileref:{rel_path}"
    ref = uid(key)
    file_refs[rel_path] = ref
    return ref


def file_type_for(rel_path: str) -> str:
    if rel_path.endswith(".swift"):
        return "sourcecode.swift"
    if rel_path.endswith(".xcassets"):
        return "folder.assetcatalog"
    if rel_path.endswith(".plist"):
        return "text.plist.xml"
    if rel_path.endswith(".xcconfig"):
        return "text.xcconfig"
    if rel_path.endswith(".entitlements"):
        return "text.plist.entitlements"
    return "text"


def build_file(target_key: str, rel_path: str, phase_name: str, settings: dict | None = None) -> str:
    ref = file_ref(rel_path, file_type_for(rel_path))
    bf = uid(f"buildfile:{target_key}:{rel_path}")
    entry = f"\t\t{bf} /* {os.path.basename(rel_path)} in {phase_name} */ = {{isa = PBXBuildFile; fileRef = {ref} /* {os.path.basename(rel_path)} */;"
    if settings:
        entry += f" settings = {fmt(settings)};"
    entry += " };"
    return bf, entry


def rel_to_group(rel_path: str, group_path: str) -> str:
    """Path of a file relative to its PBXGroup path."""
    if rel_path.startswith(group_path + "/"):
        return rel_path[len(group_path) + 1 :]
    return os.path.basename(rel_path)


# ---------------------------------------------------------------- build files
build_file_lines: list[str] = []
app_source_bf: list[str] = []
app_resource_bf: list[str] = []
widget_source_bf: list[str] = []
tests_source_bf: list[str] = []

for rel in app_swift + shared_swift:
    bf, line = build_file("app", rel, "Sources")
    app_source_bf.append(bf)
    build_file_lines.append(line)

assets_rel = "EchoMinutes/Resources/Assets.xcassets"
bf_assets, line = build_file("app", assets_rel, "Resources")
app_resource_bf.append(bf_assets)
build_file_lines.append(line)

for rel in widget_swift + shared_swift:
    bf, line = build_file("widget", rel, "Sources")
    widget_source_bf.append(bf)
    build_file_lines.append(line)

for rel in test_swift:
    bf, line = build_file("tests", rel, "Sources")
    tests_source_bf.append(bf)
    build_file_lines.append(line)

embed_bf = uid("buildfile:app:embed:widget")
build_file_lines.append(
    f"\t\t{embed_bf} /* {WIDGET_NAME}.appex in Embed Foundation Extensions */ = {{isa = PBXBuildFile; fileRef = {WIDGET_PRODUCT} /* {WIDGET_NAME}.appex */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};"
)

# ---------------------------------------------------------------- groups
group_children: dict[str, list[str]] = {}
subdirs = ["App", "Models", "Core", "Services", "ViewModels", "Views", "Resources"]
for sub in subdirs:
    group_children[uid(f"group:EchoMinutes/{sub}")] = []

app_group_children = [uid(f"group:EchoMinutes/{sub}") for sub in subdirs]
group_children[APP_GROUP] = app_group_children
group_children[SHARED_GROUP] = [file_ref(rel, file_type_for(rel)) for rel in shared_swift]
group_children[WIDGET_GROUP] = [file_ref(rel, file_type_for(rel)) for rel in widget_swift]
group_children[TESTS_GROUP] = [file_ref(rel, file_type_for(rel)) for rel in test_swift]

config_files = [
    "Config/Info.plist",
    "Config/EchoMinutesWidgets.plist",
    "Config/Secrets.xcconfig",
    "Config/Secrets.example.xcconfig",
    "Config/EchoMinutes.iCloud.entitlements",
]
group_children[CONFIG_GROUP] = [file_ref(rel, file_type_for(rel)) for rel in config_files]
group_children[PRODUCTS_GROUP] = [APP_PRODUCT, WIDGET_PRODUCT, TESTS_PRODUCT]
group_children[MAIN_GROUP] = [APP_GROUP, SHARED_GROUP, WIDGET_GROUP, TESTS_GROUP, CONFIG_GROUP, PRODUCTS_GROUP]

# Files by subgroup
for rel in app_swift:
    parts = rel.split("/")
    sub = parts[1] if len(parts) >= 3 else None
    if sub in subdirs:
        group_children[uid(f"group:EchoMinutes/{sub}")].append(file_ref(rel, file_type_for(rel)))
    else:
        group_children[APP_GROUP].append(file_ref(rel, file_type_for(rel)))
group_children[uid("group:EchoMinutes/Resources")].append(file_ref(assets_rel, file_type_for(assets_rel)))

# ---------------------------------------------------------------- file reference lines
file_ref_lines: list[str] = []
for rel, ref in sorted(file_refs.items(), key=lambda item: item[0]):
    name = os.path.basename(rel)
    file_ref_lines.append(
        f"\t\t{ref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {file_type_for(rel)}; path = {q(name)}; sourceTree = \"<group>\"; }};"
    )
file_ref_lines.append(
    f"\t\t{APP_PRODUCT} /* {PROJECT_NAME}.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {PROJECT_NAME}.app; sourceTree = BUILT_PRODUCTS_DIR; }};"
)
file_ref_lines.append(
    f"\t\t{WIDGET_PRODUCT} /* {WIDGET_NAME}.appex */ = {{isa = PBXFileReference; explicitFileType = \"wrapper.app-extension\"; includeInIndex = 0; path = {WIDGET_NAME}.appex; sourceTree = BUILT_PRODUCTS_DIR; }};"
)
file_ref_lines.append(
    f"\t\t{TESTS_PRODUCT} /* {TESTS_NAME}.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = {TESTS_NAME}.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};"
)

# ---------------------------------------------------------------- group lines
group_lines: list[str] = []
group_info = {
    MAIN_GROUP: (None, None, "Main"),
    PRODUCTS_GROUP: (None, None, "Products"),
    CONFIG_GROUP: ("Config", "Config", "Config"),
    APP_GROUP: ("EchoMinutes", "EchoMinutes", "EchoMinutes"),
    SHARED_GROUP: ("EchoMinutesShared", "EchoMinutesShared", "EchoMinutesShared"),
    WIDGET_GROUP: ("EchoMinutesWidgets", "EchoMinutesWidgets", "EchoMinutesWidgets"),
    TESTS_GROUP: ("EchoMinutesTests", "EchoMinutesTests", "EchoMinutesTests"),
}
for sub in subdirs:
    group_info[uid(f"group:EchoMinutes/{sub}")] = (sub, sub, sub)

for gid, children in group_children.items():
    name, path, comment = group_info[gid]
    if not children and name is None:
        continue
    children_str = "".join(f"\t\t\t\t{c} /* {os.path.basename(file_refs_inv.get(c, comment))} */,\n" for c in children) if False else ""
    lines = [f"\t\t{gid} /* {comment} */ = {{", "\t\t\tisa = PBXGroup;", "\t\t\tchildren = ("]
    for child in children:
        lines.append(f"\t\t\t\t{child},")
    lines.append("\t\t\t);")
    if name is not None:
        lines.append(f"\t\t\tname = {q(name)};")
    if path is not None:
        lines.append(f"\t\t\tpath = {q(path)};")
    lines.append("\t\t\tsourceTree = \"<group>\";")
    lines.append("\t\t};")
    group_lines.append("\n".join(lines))

file_refs_inv = {v: k for k, v in file_refs.items()}

# ---------------------------------------------------------------- build phases
def sources_phase(pid: str, name: str, files: list[str]) -> str:
    lines = [f"\t\t{pid} /* {name} */ = {{", "\t\t\tisa = PBXSourcesBuildPhase;", "\t\t\tbuildActionMask = 2147483647;", "\t\t\tfiles = ("]
    lines += [f"\t\t\t\t{f}," for f in files]
    lines += ["\t\t\t);", "\t\t\trunOnlyForDeploymentPostprocessing = 0;", "\t\t};"]
    return "\n".join(lines)


def frameworks_phase(pid: str, name: str) -> str:
    return "\n".join([
        f"\t\t{pid} /* {name} */ = {{",
        "\t\t\tisa = PBXFrameworksBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
    ])


def resources_phase(pid: str, name: str, files: list[str]) -> str:
    lines = [f"\t\t{pid} /* {name} */ = {{", "\t\t\tisa = PBXResourcesBuildPhase;", "\t\t\tbuildActionMask = 2147483647;", "\t\t\tfiles = ("]
    lines += [f"\t\t\t\t{f}," for f in files]
    lines += ["\t\t\t);", "\t\t\trunOnlyForDeploymentPostprocessing = 0;", "\t\t};"]
    return "\n".join(lines)


embed_phase = "\n".join([
    f"\t\t{APP_EMBED} /* Embed Foundation Extensions */ = {{",
    "\t\t\tisa = PBXCopyFilesBuildPhase;",
    "\t\t\tbuildActionMask = 2147483647;",
    "\t\t\tdstPath = \"\";",
    "\t\t\tdstSubfolderSpec = 13;",
    "\t\t\tfiles = (",
    f"\t\t\t\t{embed_bf} /* {WIDGET_NAME}.appex in Embed Foundation Extensions */,",
    "\t\t\t);",
    "\t\t\tname = \"Embed Foundation Extensions\";",
    "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
    "\t\t};",
])

phase_lines = [
    sources_phase(APP_SOURCES, "Sources", app_source_bf),
    frameworks_phase(APP_FRAMEWORKS, "Frameworks"),
    resources_phase(APP_RESOURCES, "Resources", app_resource_bf),
    embed_phase,
    sources_phase(WIDGET_SOURCES, "Sources", widget_source_bf),
    frameworks_phase(WIDGET_FRAMEWORKS, "Frameworks"),
    resources_phase(WIDGET_RESOURCES, "Resources", []),
    sources_phase(TESTS_SOURCES, "Sources", tests_source_bf),
    frameworks_phase(TESTS_FRAMEWORKS, "Frameworks"),
    resources_phase(TESTS_RESOURCES, "Resources", []),
]

# ---------------------------------------------------------------- targets & project
proxy_lines = [
    f"\t\t{PROXY_WIDGET} /* PBXContainerItemProxy */ = {{isa = PBXContainerItemProxy; containerPortal = {PROJECT} /* Project object */; proxyType = 1; remoteGlobalIDString = {WIDGET_TARGET}; remoteInfo = {WIDGET_NAME}; }};",
    f"\t\t{PROXY_APP} /* PBXContainerItemProxy */ = {{isa = PBXContainerItemProxy; containerPortal = {PROJECT} /* Project object */; proxyType = 1; remoteGlobalIDString = {APP_TARGET}; remoteInfo = {PROJECT_NAME}; }};",
]

dependency_lines = [
    f"\t\t{APP_DEP_WIDGET} /* PBXTargetDependency */ = {{isa = PBXTargetDependency; target = {WIDGET_TARGET} /* {WIDGET_NAME} */; targetProxy = {PROXY_WIDGET} /* PBXContainerItemProxy */; }};",
    f"\t\t{TESTS_DEP_APP} /* PBXTargetDependency */ = {{isa = PBXTargetDependency; target = {APP_TARGET} /* {PROJECT_NAME} */; targetProxy = {PROXY_APP} /* PBXContainerItemProxy */; }};",
]

target_lines = [
    "\n".join([
        f"\t\t{APP_TARGET} /* {PROJECT_NAME} */ = {{",
        "\t\t\tisa = PBXNativeTarget;",
        f"\t\t\tbuildConfigurationList = {APP_CONFIG_LIST} /* Build configuration list for PBXNativeTarget \"{PROJECT_NAME}\" */;",
        "\t\t\tbuildPhases = (",
        f"\t\t\t\t{APP_SOURCES} /* Sources */,",
        f"\t\t\t\t{APP_FRAMEWORKS} /* Frameworks */,",
        f"\t\t\t\t{APP_RESOURCES} /* Resources */,",
        f"\t\t\t\t{APP_EMBED} /* Embed Foundation Extensions */,",
        "\t\t\t);",
        "\t\t\tbuildRules = (",
        "\t\t\t);",
        "\t\t\tdependencies = (",
        f"\t\t\t\t{APP_DEP_WIDGET} /* PBXTargetDependency */,",
        "\t\t\t);",
        f"\t\t\tname = {PROJECT_NAME};",
        f"\t\t\tproductName = {PROJECT_NAME};",
        f"\t\t\tproductReference = {APP_PRODUCT} /* {PROJECT_NAME}.app */;",
        "\t\t\tproductType = \"com.apple.product-type.application\";",
        "\t\t};",
    ]),
    "\n".join([
        f"\t\t{WIDGET_TARGET} /* {WIDGET_NAME} */ = {{",
        "\t\t\tisa = PBXNativeTarget;",
        f"\t\t\tbuildConfigurationList = {WIDGET_CONFIG_LIST} /* Build configuration list for PBXNativeTarget \"{WIDGET_NAME}\" */;",
        "\t\t\tbuildPhases = (",
        f"\t\t\t\t{WIDGET_SOURCES} /* Sources */,",
        f"\t\t\t\t{WIDGET_FRAMEWORKS} /* Frameworks */,",
        f"\t\t\t\t{WIDGET_RESOURCES} /* Resources */,",
        "\t\t\t);",
        "\t\t\tbuildRules = (",
        "\t\t\t);",
        "\t\t\tdependencies = (",
        "\t\t\t);",
        f"\t\t\tname = {WIDGET_NAME};",
        f"\t\t\tproductName = {WIDGET_NAME};",
        f"\t\t\tproductReference = {WIDGET_PRODUCT} /* {WIDGET_NAME}.appex */;",
        "\t\t\tproductType = \"com.apple.product-type.app-extension\";",
        "\t\t};",
    ]),
    "\n".join([
        f"\t\t{TESTS_TARGET} /* {TESTS_NAME} */ = {{",
        "\t\t\tisa = PBXNativeTarget;",
        f"\t\t\tbuildConfigurationList = {TESTS_CONFIG_LIST} /* Build configuration list for PBXNativeTarget \"{TESTS_NAME}\" */;",
        "\t\t\tbuildPhases = (",
        f"\t\t\t\t{TESTS_SOURCES} /* Sources */,",
        f"\t\t\t\t{TESTS_FRAMEWORKS} /* Frameworks */,",
        f"\t\t\t\t{TESTS_RESOURCES} /* Resources */,",
        "\t\t\t);",
        "\t\t\tbuildRules = (",
        "\t\t\t);",
        "\t\t\tdependencies = (",
        f"\t\t\t\t{TESTS_DEP_APP} /* PBXTargetDependency */,",
        "\t\t\t);",
        f"\t\t\tname = {TESTS_NAME};",
        f"\t\t\tproductName = {TESTS_NAME};",
        f"\t\t\tproductReference = {TESTS_PRODUCT} /* {TESTS_NAME}.xctest */;",
        "\t\t\tproductType = \"com.apple.product-type.bundle.unit-test\";",
        "\t\t};",
    ]),
]

project_lines = [
    f"\t\t{PROJECT} /* Project object */ = {{",
    "\t\t\tisa = PBXProject;",
    "\t\t\tattributes = {",
    "\t\t\t\tBuildIndependentTargetsInParallel = 1;",
    "\t\t\t\tLastSwiftUpdateCheck = 1500;",
    "\t\t\t\tLastUpgradeCheck = 1500;",
    "\t\t\t\tTargetAttributes = {",
    f"\t\t\t\t\t{APP_TARGET} = {{",
    "\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;",
    "\t\t\t\t\t};",
    f"\t\t\t\t\t{WIDGET_TARGET} = {{",
    "\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;",
    "\t\t\t\t\t};",
    f"\t\t\t\t\t{TESTS_TARGET} = {{",
    "\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;",
    f"\t\t\t\t\t\tTestTargetID = {APP_TARGET};",
    "\t\t\t\t\t};",
    "\t\t\t\t};",
    "\t\t\t};",
    f"\t\t\tbuildConfigurationList = {PROJ_CONFIG_LIST} /* Build configuration list for PBXProject \"{PROJECT_NAME}\" */;",
    "\t\t\tcompatibilityVersion = \"Xcode 14.0\";",
    "\t\t\tdevelopmentRegion = en;",
    "\t\t\thasScannedForEncodings = 0;",
    "\t\t\tknownRegions = (",
    "\t\t\t\ten,",
    "\t\t\t\tBase,",
    "\t\t\t\t\"zh-Hans\",",
    "\t\t\t);",
    f"\t\t\tmainGroup = {MAIN_GROUP};",
    f"\t\t\tproductRefGroup = {PRODUCTS_GROUP} /* Products */;",
    "\t\t\tprojectDirPath = \"\";",
    "\t\t\tprojectRoot = \"\";",
    "\t\t\ttargets = (",
    f"\t\t\t\t{APP_TARGET} /* {PROJECT_NAME} */,",
    f"\t\t\t\t{WIDGET_TARGET} /* {WIDGET_NAME} */,",
    f"\t\t\t\t{TESTS_TARGET} /* {TESTS_NAME} */,",
    "\t\t\t);",
    "\t\t};",
]

# ---------------------------------------------------------------- build configurations
project_debug_settings = {
    "ALWAYS_SEARCH_USER_PATHS": "NO",
    "CLANG_ANALYZER_NONNULL": "YES",
    "CLANG_CXX_LANGUAGE_STANDARD": "gnu++20",
    "CLANG_ENABLE_MODULES": "YES",
    "CLANG_ENABLE_OBJC_ARC": "YES",
    "CLANG_ENABLE_OBJC_WEAK": "YES",
    "CLANG_WARN_BOOL_CONVERSION": "YES",
    "CLANG_WARN_CONSTANT_CONVERSION": "YES",
    "CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS": "YES",
    "CLANG_WARN_DIRECT_OBJC_ISA_USAGE": "YES_ERROR",
    "CLANG_WARN_DOCUMENTATION_COMMENTS": "YES",
    "CLANG_WARN_EMPTY_BODY": "YES",
    "CLANG_WARN_ENUM_CONVERSION": "YES",
    "CLANG_WARN_INFINITE_RECURSION": "YES",
    "CLANG_WARN_INT_CONVERSION": "YES",
    "CLANG_WARN_NON_LITERAL_NULL_CONVERSION": "YES",
    "CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF": "YES",
    "CLANG_WARN_OBJC_LITERAL_CONVERSION": "YES",
    "CLANG_WARN_OBJC_ROOT_CLASS": "YES_ERROR",
    "CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER": "YES",
    "CLANG_WARN_RANGE_LOOP_ANALYSIS": "YES",
    "CLANG_WARN_STRICT_PROTOTYPES": "YES",
    "CLANG_WARN_SUSPICIOUS_MOVE": "YES",
    "CLANG_WARN_UNGUARDED_AVAILABILITY": "YES_AGGRESSIVE",
    "CLANG_WARN_UNREACHABLE_CODE": "YES",
    "CLANG_WARN__DUPLICATE_METHOD_MATCH": "YES",
    "COPY_PHASE_STRIP": "NO",
    "DEBUG_INFORMATION_FORMAT": "dwarf",
    "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "ENABLE_TESTABILITY": "YES",
    "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
    "GCC_C_LANGUAGE_STANDARD": "gnu17",
    "GCC_DYNAMIC_NO_PIC": "NO",
    "GCC_NO_COMMON_BLOCKS": "YES",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "GCC_PREPROCESSOR_DEFINITIONS": ["DEBUG=1", "$(inherited)"],
    "GCC_WARN_64_TO_32_BIT_CONVERSION": "YES",
    "GCC_WARN_ABOUT_RETURN_TYPE": "YES_ERROR",
    "GCC_WARN_UNDECLARED_SELECTOR": "YES",
    "GCC_WARN_UNINITIALIZED_AUTOS": "YES_AGGRESSIVE",
    "GCC_WARN_UNUSED_FUNCTION": "YES",
    "GCC_WARN_UNUSED_VARIABLE": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": DEPLOYMENT_TARGET,
    "LOCALIZATION_PREFERS_STRING_CATALOGS": "YES",
    "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE",
    "MTL_FAST_MATH": "YES",
    "ONLY_ACTIVE_ARCH": "YES",
    "SDKROOT": "iphoneos",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG $(inherited)",
    "SWIFT_OPTIMIZATION_LEVEL": "-Onone",
    "SWIFT_STRICT_CONCURRENCY": "minimal",
    "SWIFT_VERSION": SWIFT_VERSION,
}

project_release_settings = dict(project_debug_settings)
project_release_settings.update({
    "COPY_PHASE_STRIP": "NO",
    "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym",
    "ENABLE_NS_ASSERTIONS": "NO",
    "ENABLE_TESTABILITY": "NO",
    "MTL_ENABLE_DEBUG_INFO": "NO",
    "ONLY_ACTIVE_ARCH": "NO",
    "SWIFT_COMPILATION_MODE": "wholemodule",
    "SWIFT_OPTIMIZATION_LEVEL": "-O",
    "VALIDATE_PRODUCT": "YES",
})
project_release_settings.pop("GCC_DYNAMIC_NO_PIC", None)
project_release_settings.pop("GCC_OPTIMIZATION_LEVEL", None)
project_release_settings.pop("GCC_PREPROCESSOR_DEFINITIONS", None)

app_common_settings = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": "",
    "GENERATE_INFOPLIST_FILE": "NO",
    "INFOPLIST_FILE": "Config/Info.plist",
    "IPHONEOS_DEPLOYMENT_TARGET": DEPLOYMENT_TARGET,
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
    "MARKETING_VERSION": "1.0.0",
    "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID,
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "SWIFT_EMIT_LOC_STRINGS": "NO",
    "SWIFT_STRICT_CONCURRENCY": "minimal",
    "SWIFT_VERSION": SWIFT_VERSION,
    "TARGETED_DEVICE_FAMILY": "1,2",
}

widget_common_settings = {
    "APPLICATION_EXTENSION_API_ONLY": "YES",
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": "",
    "GENERATE_INFOPLIST_FILE": "NO",
    "INFOPLIST_FILE": "Config/EchoMinutesWidgets.plist",
    "IPHONEOS_DEPLOYMENT_TARGET": DEPLOYMENT_TARGET,
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"],
    "MARKETING_VERSION": "1.0.0",
    "PRODUCT_BUNDLE_IDENTIFIER": f"{BUNDLE_ID}.widget",
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "SKIP_INSTALL": "YES",
    "SWIFT_EMIT_LOC_STRINGS": "NO",
    "SWIFT_STRICT_CONCURRENCY": "minimal",
    "SWIFT_VERSION": SWIFT_VERSION,
    "TARGETED_DEVICE_FAMILY": "1,2",
}

tests_common_settings = {
    "BUNDLE_LOADER": "$(TEST_HOST)",
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": "",
    "GENERATE_INFOPLIST_FILE": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": DEPLOYMENT_TARGET,
    "MARKETING_VERSION": "1.0.0",
    "PRODUCT_BUNDLE_IDENTIFIER": f"{BUNDLE_ID}.tests",
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "SWIFT_EMIT_LOC_STRINGS": "NO",
    "SWIFT_STRICT_CONCURRENCY": "minimal",
    "SWIFT_VERSION": SWIFT_VERSION,
    "TARGETED_DEVICE_FAMILY": "1,2",
    "TEST_HOST": "$(BUILT_PRODUCTS_DIR)/EchoMinutes.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/EchoMinutes",
}


def config_lines(cid: str, name: str, settings: dict, base_ref: str | None = None, comment: str = "") -> str:
    lines = [f"\t\t{cid} /* {comment or name} */ = {{", "\t\t\tisa = XCBuildConfiguration;"]
    if base_ref:
        lines.append(f"\t\t\tbaseConfigurationReference = {base_ref} /* Secrets.xcconfig */;")
    lines.append("\t\t\tbuildSettings = {")
    for key in sorted(settings):
        lines.append(f"\t\t\t\t{key} = {fmt(settings[key])};")
    lines.append("\t\t\t};")
    lines.append(f"\t\t\tname = {name};")
    lines.append("\t\t};")
    return "\n".join(lines)


config_lines_list = [
    config_lines(PROJ_DEBUG, "Debug", project_debug_settings, SECRETS_REF, f"Debug (project)"),
    config_lines(PROJ_RELEASE, "Release", project_release_settings, SECRETS_REF, f"Release (project)"),
    config_lines(APP_DEBUG, "Debug", app_common_settings, None, "Debug"),
    config_lines(APP_RELEASE, "Release", app_common_settings, None, "Release"),
    config_lines(WIDGET_DEBUG, "Debug", widget_common_settings, None, "Debug"),
    config_lines(WIDGET_RELEASE, "Release", widget_common_settings, None, "Release"),
    config_lines(TESTS_DEBUG, "Debug", tests_common_settings, None, "Debug"),
    config_lines(TESTS_RELEASE, "Release", tests_common_settings, None, "Release"),
]


def config_list(cid: str, comment: str, debug: str, release: str) -> str:
    return "\n".join([
        f"\t\t{cid} /* {comment} */ = {{",
        "\t\t\tisa = XCConfigurationList;",
        "\t\t\tbuildConfigurations = (",
        f"\t\t\t\t{debug} /* Debug */,",
        f"\t\t\t\t{release} /* Release */,",
        "\t\t\t);",
        "\t\t\tdefaultConfigurationIsVisible = 0;",
        "\t\t\tdefaultConfigurationName = Release;",
        "\t\t};",
    ])


config_list_lines = [
    config_list(PROJ_CONFIG_LIST, f"Build configuration list for PBXProject \"{PROJECT_NAME}\"", PROJ_DEBUG, PROJ_RELEASE),
    config_list(APP_CONFIG_LIST, f"Build configuration list for PBXNativeTarget \"{PROJECT_NAME}\"", APP_DEBUG, APP_RELEASE),
    config_list(WIDGET_CONFIG_LIST, f"Build configuration list for PBXNativeTarget \"{WIDGET_NAME}\"", WIDGET_DEBUG, WIDGET_RELEASE),
    config_list(TESTS_CONFIG_LIST, f"Build configuration list for PBXNativeTarget \"{TESTS_NAME}\"", TESTS_DEBUG, TESTS_RELEASE),
]

# ---------------------------------------------------------------- emit pbxproj
sections = [
    ("PBXBuildFile", build_file_lines),
    ("PBXContainerItemProxy", proxy_lines),
    ("PBXCopyFilesBuildPhase", [embed_phase]),
    ("PBXFileReference", file_ref_lines),
    ("PBXFrameworksBuildPhase", [p for p in phase_lines if "PBXFrameworksBuildPhase" in p]),
    ("PBXGroup", group_lines),
    ("PBXNativeTarget", target_lines),
    ("PBXProject", project_lines),
    ("PBXResourcesBuildPhase", [p for p in phase_lines if "PBXResourcesBuildPhase" in p]),
    ("PBXSourcesBuildPhase", [p for p in phase_lines if "PBXSourcesBuildPhase" in p]),
    ("PBXTargetDependency", dependency_lines),
    ("XCBuildConfiguration", config_lines_list),
    ("XCConfigurationList", config_list_lines),
]

out = ["// !$*UTF8*$!", "{", "\tarchiveVersion = 1;", "\tclasses = {", "\t};", "\tobjectVersion = 56;", "\tobjects = {", ""]
for name, lines in sections:
    out.append(f"/* Begin {name} section */")
    out.extend(lines)
    out.append(f"/* End {name} section */")
    out.append("")
out += ["\t};", f"\trootObject = {PROJECT} /* Project object */;", "}", ""]

project_dir = ROOT / f"{PROJECT_NAME}.xcodeproj"
project_dir.mkdir(exist_ok=True)
(project_dir / "project.pbxproj").write_text("\n".join(out), encoding="utf-8")

# ---------------------------------------------------------------- workspace
workspace_dir = project_dir / "project.xcworkspace"
workspace_dir.mkdir(exist_ok=True)
(workspace_dir / "contents.xcworkspacedata").write_text(
    "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<Workspace\n   version = \"1.0\">\n   <FileRef\n      location = \"self:\">\n   </FileRef>\n</Workspace>\n",
    encoding="utf-8",
)

# ---------------------------------------------------------------- scheme
scheme_dir = project_dir / "xcshareddata" / "xcschemes"
scheme_dir.mkdir(parents=True, exist_ok=True)


def buildable_ref(blueprint_id: str, name: str, product: str) -> str:
    return (
        f'               <BuildableReference\n'
        f'                  BuildableIdentifier = "primary"\n'
        f'                  BlueprintIdentifier = "{blueprint_id}"\n'
        f'                  BuildableName = "{product}"\n'
        f'                  BlueprintName = "{name}"\n'
        f'                  ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">\n'
        f'               </BuildableReference>\n'
    )


scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1500"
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
{buildable_ref(APP_TARGET, PROJECT_NAME, f"{PROJECT_NAME}.app")}         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference
            skipped = "NO">
{buildable_ref(TESTS_TARGET, TESTS_NAME, f"{TESTS_NAME}.xctest")}         </TestableReference>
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
{buildable_ref(APP_TARGET, PROJECT_NAME, f"{PROJECT_NAME}.app")}      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
{buildable_ref(APP_TARGET, PROJECT_NAME, f"{PROJECT_NAME}.app")}      </BuildableProductRunnable>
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
(scheme_dir / f"{PROJECT_NAME}.xcscheme").write_text(scheme, encoding="utf-8")

print("Generated", project_dir)
print("App sources:", len(app_swift) + len(shared_swift))
print("Widget sources:", len(widget_swift) + len(shared_swift))
print("Test sources:", len(test_swift))
