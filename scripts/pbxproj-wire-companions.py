#!/usr/bin/env python3
"""Wire the companions (watch app, complications, widgets) into Ikeru.xcodeproj.

Declares, in one readable place, everything the companions need from the
project file:

- the `IkeruWatchWidget` target: complications only exist inside a WidgetKit
  extension embedded in the watch app, never in the watch app itself;
- which target compiles which shared source;
- the content bundle (kana and kanji strokes) each of them prints from;
- the watch app's entitlements (the app group its complications read).

Hand-written for the same reason as `pbxproj-add-share-extension.py`: a target
authored in Xcode arrives with dozens of unrelated reformattings. Everything
mirrors the existing `IkeruWidget` target.

Idempotent: run it again after taking somebody else's version of the project
file in a merge, and only what is missing comes back.

Usage:
    python3 scripts/pbxproj-wire-companions.py
"""
from __future__ import annotations

import importlib.util
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("pbx", REPO / "scripts" / "pbxproj-add-files.py")
pbx = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(pbx)

APP, WATCH, WIDGET, WATCH_WIDGET = "Ikeru", "IkeruWatch", "IkeruWidget", "IkeruWatchWidget"
EVERYWHERE = (APP, WATCH, WIDGET, WATCH_WIDGET)
COMPANIONS = (WATCH, WIDGET, WATCH_WIDGET)

SOURCES: dict[str, tuple[str, ...]] = {
    "Shared/IkeruPlatformTheme.swift": EVERYWHERE,
    "Shared/CompanionText.swift": EVERYWHERE,
    "Shared/EstampeStill.swift": EVERYWHERE,
    "Shared/GardenSample.swift": EVERYWHERE,
    "Shared/WidgetSnapshotStore.swift": EVERYWHERE,
    "Shared/WidgetDeepLink.swift": EVERYWHERE,
    "Shared/GardenEntry.swift": EVERYWHERE,
    "Shared/GardenAccessoryView.swift": EVERYWHERE,
    # The app only compiles these three for its debug gallery.
    "Shared/GardenWidgetView.swift": (APP, WIDGET),
    "Shared/MemoryCardView.swift": (APP, WIDGET),
    "Shared/SessionActivityViews.swift": (APP, WIDGET),
    "Shared/WatchGardenPayload.swift": (APP, WATCH),
    "Ikeru/Views/Shared/Grain/GrainTint.swift": COMPANIONS,
    "Ikeru/Views/Shared/Grain/GrainGlyphView.swift": COMPANIONS,
    "Ikeru/Views/Shared/Grain/GrainBokashi.swift": COMPANIONS,
    "IkeruWatchWidget/IkeruWatchWidgetBundle.swift": (WATCH_WIDGET,),
}
RESOURCES: dict[str, tuple[str, ...]] = {
    "n5-content.sqlite": COMPANIONS,
    "Localizable.xcstrings": (WATCH_WIDGET,),
}

TARGET = pbx.identifier(f"target:{WATCH_WIDGET}")
PRODUCT = pbx.identifier(f"product:{WATCH_WIDGET}")

SETTINGS = f"""\t\t\t\tCODE_SIGN_ENTITLEMENTS = {WATCH_WIDGET}/{WATCH_WIDGET}.entitlements;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = {WATCH_WIDGET}/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t\t"@executable_path/../../Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.ikeru.app.watch.widget;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSDKROOT = watchos;
\t\t\t\tSKIP_INSTALL = YES;
\t\t\t\tTARGETED_DEVICE_FAMILY = 4;
\t\t\t\tWATCHOS_DEPLOYMENT_TARGET = 10.0;
"""


def identifier(role: str) -> str:
    return pbx.identifier(f"{WATCH_WIDGET}:{role}")


def before(text: str, section: str, block: str) -> str:
    marker = f"/* End {section} section */"
    if marker not in text:
        raise SystemExit(f"section introuvable : {section}")
    return text.replace(marker, block + marker, 1)


def into_list(text: str, owner: str, name: str, key: str, entry: str) -> str:
    match = re.search(
        rf"\t\t{owner} (?:/\* {re.escape(name)} \*/ )?= \{{\n(?:.*\n)*?\t\t\t{key} = \(\n", text)
    if not match:
        raise SystemExit(f"liste {key} introuvable pour {name}")
    return text[:match.end()] + entry + text[match.end():]


def target_id(text: str, name: str) -> str:
    match = re.search(rf"\t\t([0-9A-F]{{24}}) /\* {name} \*/ = \{{\n\t\t\tisa = PBXNativeTarget;", text)
    if not match:
        raise SystemExit(f"target {name} introuvable")
    return match.group(1)


def phase_id(text: str, target: str, phase: str) -> str:
    start = text.index(f"\t\t{target_id(text, target)} /* {target} */ = {{")
    match = re.search(rf"\t\t\t\t([0-9A-F]{{24}}) /\* {phase} \*/,", text[start:text.index("\n\t\t};", start)])
    if not match:
        raise SystemExit(f"phase {phase} de {target} introuvable")
    return match.group(1)


def file_reference(text: str, path: str) -> str | None:
    """Reference of `path`, found by its last component within its own group."""
    group = pbx.group_id(text, str(Path(path).parent))
    if group is None:
        return None
    start = re.search(rf"\t\t{group} (?:/\* .+? \*/ )?= \{{\n\t\t\tisa = PBXGroup;", text)
    block = text[start.end():text.index("\n\t\t};", start.end())]
    match = re.search(rf"\t\t\t\t([0-9A-F]{{24}}) /\* {re.escape(Path(path).name)} \*/,", block)
    return match.group(1) if match else None


def is_built(text: str, phase: str, kind: str, name: str) -> bool:
    start = text.index(f"\t\t{phase} /* {kind} */ = {{\n\t\t\tisa")
    return f"/* {name} in {kind} */" in text[start:text.index("\n\t\t};", start)]


def share(text: str, target: str, kind: str, name: str, reference: str, seed: str) -> str:
    phase = phase_id(text, target, kind)
    if is_built(text, phase, kind, name):
        return text
    build = pbx.identifier(f"build:{target}:{seed}")
    print(f"+ {seed} -> {target}")
    text = before(text, "PBXBuildFile", f"\t\t{build} /* {name} in {kind} */ = "
                  f"{{isa = PBXBuildFile; fileRef = {reference} /* {name} */; }};\n")
    return into_list(text, phase, kind, "files", f"\t\t\t\t{build} /* {name} in {kind} */,\n")


def add_target(text: str) -> str:
    if TARGET in text:
        return text
    print(f"+ target {WATCH_WIDGET}")
    project = re.search(r"\t\t([0-9A-F]{24}) /\* Project object \*/ = \{", text).group(1)
    core, embed = identifier("core"), identifier("embed-phase")

    text = before(text, "PBXBuildFile",
        f"\t\t{identifier('core-build')} /* IkeruCore in Frameworks */ = {{isa = PBXBuildFile; "
        f"productRef = {core} /* IkeruCore */; }};\n"
        f"\t\t{identifier('embed-build')} /* {WATCH_WIDGET}.appex in Embed Foundation Extensions */ = "
        f"{{isa = PBXBuildFile; fileRef = {PRODUCT} /* {WATCH_WIDGET}.appex */; "
        f"settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};\n")
    text = before(text, "PBXContainerItemProxy",
        f"\t\t{identifier('proxy')} /* PBXContainerItemProxy */ = {{\n\t\t\tisa = PBXContainerItemProxy;\n"
        f"\t\t\tcontainerPortal = {project} /* Project object */;\n\t\t\tproxyType = 1;\n"
        f"\t\t\tremoteGlobalIDString = {TARGET};\n\t\t\tremoteInfo = {WATCH_WIDGET};\n\t\t}};\n")
    text = before(text, "PBXCopyFilesBuildPhase",
        f"\t\t{embed} /* Embed Foundation Extensions */ = {{\n\t\t\tisa = PBXCopyFilesBuildPhase;\n"
        f"\t\t\tbuildActionMask = 2147483647;\n\t\t\tdstPath = \"\";\n\t\t\tdstSubfolderSpec = 13;\n"
        f"\t\t\tfiles = (\n\t\t\t\t{identifier('embed-build')} /* {WATCH_WIDGET}.appex in Embed Foundation Extensions */,\n"
        f"\t\t\t);\n\t\t\tname = \"Embed Foundation Extensions\";\n"
        f"\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};\n")
    text = before(text, "PBXFileReference",
        f"\t\t{PRODUCT} /* {WATCH_WIDGET}.appex */ = {{isa = PBXFileReference; "
        f"explicitFileType = \"wrapper.app-extension\"; includeInIndex = 0; path = {WATCH_WIDGET}.appex; "
        f"sourceTree = BUILT_PRODUCTS_DIR; }};\n")
    text = before(text, "PBXFrameworksBuildPhase",
        f"\t\t{identifier('frameworks')} /* Frameworks */ = {{\n\t\t\tisa = PBXFrameworksBuildPhase;\n"
        f"\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n"
        f"\t\t\t\t{identifier('core-build')} /* IkeruCore in Frameworks */,\n\t\t\t);\n"
        f"\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};\n")
    for role, isa, label in (("sources", "PBXSourcesBuildPhase", "Sources"),
                             ("resources", "PBXResourcesBuildPhase", "Resources")):
        text = before(text, isa,
            f"\t\t{identifier(role)} /* {label} */ = {{\n\t\t\tisa = {isa};\n"
            f"\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n\t\t\t);\n"
            f"\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};\n")
    text = before(text, "PBXNativeTarget",
        f"\t\t{TARGET} /* {WATCH_WIDGET} */ = {{\n\t\t\tisa = PBXNativeTarget;\n"
        f"\t\t\tbuildConfigurationList = {identifier('configurations')} /* Build configuration list for "
        f"PBXNativeTarget \"{WATCH_WIDGET}\" */;\n\t\t\tbuildPhases = (\n"
        f"\t\t\t\t{identifier('sources')} /* Sources */,\n\t\t\t\t{identifier('frameworks')} /* Frameworks */,\n"
        f"\t\t\t\t{identifier('resources')} /* Resources */,\n\t\t\t);\n\t\t\tbuildRules = (\n\t\t\t);\n"
        f"\t\t\tdependencies = (\n\t\t\t);\n\t\t\tname = {WATCH_WIDGET};\n\t\t\tpackageProductDependencies = (\n"
        f"\t\t\t\t{core} /* IkeruCore */,\n\t\t\t);\n\t\t\tproductName = {WATCH_WIDGET};\n"
        f"\t\t\tproductReference = {PRODUCT} /* {WATCH_WIDGET}.appex */;\n"
        f"\t\t\tproductType = \"com.apple.product-type.app-extension\";\n\t\t}};\n")
    text = before(text, "PBXTargetDependency",
        f"\t\t{identifier('dependency')} /* PBXTargetDependency */ = {{\n\t\t\tisa = PBXTargetDependency;\n"
        f"\t\t\ttarget = {TARGET} /* {WATCH_WIDGET} */;\n"
        f"\t\t\ttargetProxy = {identifier('proxy')} /* PBXContainerItemProxy */;\n\t\t}};\n")
    text = before(text, "XCBuildConfiguration", "".join(
        f"\t\t{identifier(name)} /* {name} */ = {{\n\t\t\tisa = XCBuildConfiguration;\n"
        f"\t\t\tbuildSettings = {{\n{SETTINGS}\t\t\t}};\n\t\t\tname = {name};\n\t\t}};\n"
        for name in ("Debug", "Release")))
    text = before(text, "XCConfigurationList",
        f"\t\t{identifier('configurations')} /* Build configuration list for PBXNativeTarget \"{WATCH_WIDGET}\" */ = {{\n"
        f"\t\t\tisa = XCConfigurationList;\n\t\t\tbuildConfigurations = (\n"
        f"\t\t\t\t{identifier('Debug')} /* Debug */,\n\t\t\t\t{identifier('Release')} /* Release */,\n\t\t\t);\n"
        f"\t\t\tdefaultConfigurationIsVisible = 0;\n\t\t\tdefaultConfigurationName = Debug;\n\t\t}};\n")
    text = before(text, "XCSwiftPackageProductDependency",
        f"\t\t{core} /* IkeruCore */ = {{\n\t\t\tisa = XCSwiftPackageProductDependency;\n"
        f"\t\t\tproductName = IkeruCore;\n\t\t}};\n")

    products = re.search(r"\t\t([0-9A-F]{24}) /\* Products \*/ = \{", text).group(1)
    text = into_list(text, products, "Products", "children", f"\t\t\t\t{PRODUCT} /* {WATCH_WIDGET}.appex */,\n")
    watch = target_id(text, WATCH)
    text = into_list(text, watch, WATCH, "dependencies", f"\t\t\t\t{identifier('dependency')} /* PBXTargetDependency */,\n")
    # Last phase of the watch app, after its resources.
    start = text.index(f"\t\t{watch} /* {WATCH} */ = {{")
    end = text.index("\n\t\t\t);", text.index("buildPhases = (", start))
    text = text[:end] + f"\n\t\t\t\t{embed} /* Embed Foundation Extensions */," + text[end:]
    return re.sub(r"(\t\t\ttargets = \(\n)", rf"\1\t\t\t\t{TARGET} /* {WATCH_WIDGET} */,\n", text, count=1)


def add_watch_entitlements(text: str) -> str:
    line = f"\t\t\t\tCODE_SIGN_ENTITLEMENTS = {WATCH}/{WATCH}.entitlements;\n"
    if line in text:
        return text
    print(f"+ entitlements of {WATCH}")
    pattern = re.compile(r"(\t\t\tbuildSettings = \{\n)((?:(?!\t\t\t\};\n).*\n)*?"
                         r"\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com\.ikeru\.app\.watch;\n)")
    text, count = pattern.subn(lambda m: m.group(1) + line + m.group(2), text)
    if count != 2:
        raise SystemExit(f"{count} configurations de {WATCH} trouvées, 2 attendues")
    return text


def main() -> int:
    text = original = pbx.PBXPROJ.read_text(encoding="utf-8")
    text = add_target(text)
    text = add_watch_entitlements(text)
    for path, targets in SOURCES.items():
        if not (REPO / path).exists():
            raise SystemExit(f"fichier absent : {path}")
        reference = file_reference(text, path)
        if reference is None:
            parts = Path(path).parent.parts
            for depth in range(1, len(parts) + 1):
                text, group = pbx.add_group(text, str(Path(*parts[:depth])))
            text = pbx.add_file(text, path, group, pbx.sources_phase_for(text, targets[0]))
            print(f"+ {path} -> {targets[0]}")
            reference = file_reference(text, path)
        for target in targets:
            text = share(text, target, "Sources", Path(path).name, reference, path)
    for name, targets in RESOURCES.items():
        reference = re.search(rf"\t\t([0-9A-F]{{24}}) /\* {re.escape(name)} \*/ = \{{isa = PBXFileReference;", text).group(1)
        for target in targets:
            text = share(text, target, "Resources", name, reference, name)
    if text == original:
        print("rien à faire")
        return 0
    pbx.PBXPROJ.write_text(text, encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
