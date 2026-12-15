"""Generate the checked-in Xcode project without requiring XcodeGen or CocoaPods."""
from pathlib import Path
import hashlib
import json
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "Shiyi.xcodeproj"
objects = {}

def ident(label):
    return hashlib.sha1(label.encode()).hexdigest()[:24].upper()

def add(label, isa, **fields):
    key = ident(label)
    objects[key] = {"isa": isa, **fields}
    return key

def serialize(value, depth=0):
    pad = "\t" * depth
    if isinstance(value, dict):
        return "{\n" + "".join(f"{pad}\t{json.dumps(str(k), ensure_ascii=False)} = {serialize(v, depth+1)};\n" for k, v in value.items()) + pad + "}"
    if isinstance(value, list):
        return "(\n" + "".join(f"{pad}\t{serialize(v, depth+1)},\n" for v in value) + pad + ")"
    return str(value) if isinstance(value, int) else json.dumps(value, ensure_ascii=False)

source_refs, source_builds = [], []
for path in sorted((ROOT / "Shiyi").glob("*.swift")):
    ref = add("file:" + path.name, "PBXFileReference", lastKnownFileType="sourcecode.swift", path=path.name, sourceTree="<group>")
    source_refs.append(ref)
    source_builds.append(add("build:" + path.name, "PBXBuildFile", fileRef=ref))
asset = add("assets", "PBXFileReference", lastKnownFileType="folder.assetcatalog", path="Assets.xcassets", sourceTree="<group>")
privacy = add("privacy", "PBXFileReference", lastKnownFileType="text.xml", path="PrivacyInfo.xcprivacy", sourceTree="<group>")
resources = [add("build:assets", "PBXBuildFile", fileRef=asset), add("build:privacy", "PBXBuildFile", fileRef=privacy)]
catalog_refs = []
for name in ["RecipeCatalog.json", "FoodCatalog.json", "DataSources.txt", "ShiyiLaunchSerif-Light.ttf", "LaunchFont-OFL.txt"]:
    kind = "file.ttf" if name.endswith("ttf") else "text.json" if name.endswith("json") else "text"
    ref = add("resource:"+name, "PBXFileReference", lastKnownFileType=kind, path=name, sourceTree="<group>")
    catalog_refs.append(ref)
    resources.append(add("build:"+name, "PBXBuildFile", fileRef=ref))
test_ref = add("tests-file", "PBXFileReference", lastKnownFileType="sourcecode.swift", path="AppStoreTests.swift", sourceTree="<group>")
test_build = add("tests-build", "PBXBuildFile", fileRef=test_ref)
ui_ref = add("ui-tests-file", "PBXFileReference", lastKnownFileType="sourcecode.swift", path="MealFlowTests.swift", sourceTree="<group>")
ui_build = add("ui-tests-build", "PBXBuildFile", fileRef=ui_ref)
app_product = add("app-product", "PBXFileReference", explicitFileType="wrapper.application", includeInIndex=0, path="Shiyi.app", sourceTree="BUILT_PRODUCTS_DIR")
test_product = add("test-product", "PBXFileReference", explicitFileType="wrapper.cfbundle", includeInIndex=0, path="ShiyiTests.xctest", sourceTree="BUILT_PRODUCTS_DIR")
ui_product = add("ui-test-product", "PBXFileReference", explicitFileType="wrapper.cfbundle", includeInIndex=0, path="ShiyiUITests.xctest", sourceTree="BUILT_PRODUCTS_DIR")
app_group = add("app-group", "PBXGroup", children=source_refs+[asset, privacy]+catalog_refs, path="Shiyi", sourceTree="<group>")
test_group = add("test-group", "PBXGroup", children=[test_ref], path="ShiyiTests", sourceTree="<group>")
ui_group = add("ui-test-group", "PBXGroup", children=[ui_ref], path="ShiyiUITests", sourceTree="<group>")
product_group = add("products", "PBXGroup", children=[app_product, test_product, ui_product], name="Products", sourceTree="<group>")
main_group = add("main-group", "PBXGroup", children=[app_group, test_group, ui_group, product_group], sourceTree="<group>")

def phase(label, isa, files):
    return add(label, isa, buildActionMask=2147483647, files=files, runOnlyForDeploymentPostprocessing=0)

app_sources = phase("app-sources", "PBXSourcesBuildPhase", source_builds)
app_frameworks = phase("app-frameworks", "PBXFrameworksBuildPhase", [])
app_resources = phase("app-resources", "PBXResourcesBuildPhase", resources)
test_sources = phase("test-sources", "PBXSourcesBuildPhase", [test_build])
test_frameworks = phase("test-frameworks", "PBXFrameworksBuildPhase", [])
test_resources = phase("test-resources", "PBXResourcesBuildPhase", [])
ui_sources = phase("ui-test-sources", "PBXSourcesBuildPhase", [ui_build])
ui_frameworks = phase("ui-test-frameworks", "PBXFrameworksBuildPhase", [])
ui_resources = phase("ui-test-resources", "PBXResourcesBuildPhase", [])

common = {
    "CLANG_ENABLE_MODULES": "YES", "CLANG_ENABLE_OBJC_ARC": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": "17.0", "SDKROOT": "iphoneos",
    "SWIFT_VERSION": "5.0", "SWIFT_STRICT_CONCURRENCY": "minimal",
    "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
}
app_settings = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_STYLE": "Automatic", "DEVELOPMENT_TEAM": "",
    "CURRENT_PROJECT_VERSION": "12", "MARKETING_VERSION": "0.5.0",
    "SHIYI_ASSISTANT_SERVICE_URL": "",
    "GENERATE_INFOPLIST_FILE": "YES", "INFOPLIST_KEY_CFBundleDisplayName": "食宜",
    "INFOPLIST_FILE": "Shiyi/Info.plist",
    "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
    "INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents": "YES",
    "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone": "UIInterfaceOrientationPortrait",
    "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad": "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight",
    "PRODUCT_BUNDLE_IDENTIFIER": "com.shiyi.demo", "PRODUCT_NAME": "$(TARGET_NAME)",
    "TARGETED_DEVICE_FAMILY": "1,2", "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
    "SUPPORTS_MACCATALYST": "NO", "SWIFT_EMIT_LOC_STRINGS": "NO",
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
}
test_settings = {
    "CODE_SIGN_STYLE": "Automatic", "DEVELOPMENT_TEAM": "", "GENERATE_INFOPLIST_FILE": "YES",
    "PRODUCT_BUNDLE_IDENTIFIER": "com.shiyi.demo.tests", "PRODUCT_NAME": "$(TARGET_NAME)",
    "BUNDLE_LOADER": "$(TEST_HOST)", "TEST_HOST": "$(BUILT_PRODUCTS_DIR)/Shiyi.app/Shiyi",
    "TEST_TARGET_NAME": "Shiyi", "TARGETED_DEVICE_FAMILY": "1,2",
    "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks", "@loader_path/Frameworks"],
}
ui_settings = {
    "CODE_SIGN_STYLE": "Automatic", "DEVELOPMENT_TEAM": "", "GENERATE_INFOPLIST_FILE": "YES",
    "PRODUCT_BUNDLE_IDENTIFIER": "com.shiyi.demo.uitests", "PRODUCT_NAME": "$(TARGET_NAME)",
    "TEST_TARGET_NAME": "Shiyi", "TARGETED_DEVICE_FAMILY": "1,2",
    "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator", "SWIFT_EMIT_LOC_STRINGS": "NO",
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks", "@loader_path/Frameworks"],
}

def config_list(label, settings):
    configurations = []
    for name in ["Debug", "Release"]:
        build = dict(settings)
        if name == "Debug":
            build.update(SWIFT_OPTIMIZATION_LEVEL="-Onone", DEBUG_INFORMATION_FORMAT="dwarf", ENABLE_TESTABILITY="YES", SWIFT_ACTIVE_COMPILATION_CONDITIONS="DEBUG $(inherited)", ONLY_ACTIVE_ARCH="YES")
        else:
            build.update(SWIFT_OPTIMIZATION_LEVEL="-O", DEBUG_INFORMATION_FORMAT="dwarf-with-dsym", SWIFT_COMPILATION_MODE="wholemodule")
        configurations.append(add(f"config:{label}:{name}", "XCBuildConfiguration", buildSettings=build, name=name))
    return add("configs:"+label, "XCConfigurationList", buildConfigurations=configurations, defaultConfigurationIsVisible=0, defaultConfigurationName="Release")

project_configs = config_list("project", common)
app_configs = config_list("app", app_settings)
test_configs = config_list("tests", test_settings)
ui_configs = config_list("ui-tests", ui_settings)
app_target = add("app-target", "PBXNativeTarget", buildConfigurationList=app_configs, buildPhases=[app_sources, app_frameworks, app_resources], buildRules=[], dependencies=[], name="Shiyi", productName="Shiyi", productReference=app_product, productType="com.apple.product-type.application")
proxy = add("test-proxy", "PBXContainerItemProxy", containerPortal=ident("project"), proxyType=1, remoteGlobalIDString=app_target, remoteInfo="Shiyi")
dependency = add("test-dependency", "PBXTargetDependency", target=app_target, targetProxy=proxy)
test_target = add("test-target", "PBXNativeTarget", buildConfigurationList=test_configs, buildPhases=[test_sources, test_frameworks, test_resources], buildRules=[], dependencies=[dependency], name="ShiyiTests", productName="ShiyiTests", productReference=test_product, productType="com.apple.product-type.bundle.unit-test")
ui_target = add("ui-test-target", "PBXNativeTarget", buildConfigurationList=ui_configs, buildPhases=[ui_sources, ui_frameworks, ui_resources], buildRules=[], dependencies=[dependency], name="ShiyiUITests", productName="ShiyiUITests", productReference=ui_product, productType="com.apple.product-type.bundle.ui-testing")
project_id = add("project", "PBXProject", attributes={"BuildIndependentTargetsInParallel": "YES", "LastSwiftUpdateCheck": "1500", "LastUpgradeCheck": "1500", "TargetAttributes": {app_target: {"CreatedOnToolsVersion": "15.0"}, test_target: {"CreatedOnToolsVersion": "15.0", "TestTargetID": app_target}, ui_target: {"CreatedOnToolsVersion": "15.0", "TestTargetID": app_target}}}, buildConfigurationList=project_configs, compatibilityVersion="Xcode 15.0", developmentRegion="zh-Hans", hasScannedForEncodings=0, knownRegions=["zh-Hans", "en", "Base"], mainGroup=main_group, productRefGroup=product_group, projectDirPath="", projectRoot="", targets=[app_target, test_target, ui_target])
PROJECT.mkdir(parents=True, exist_ok=True)
(PROJECT / "project.pbxproj").write_text("// !$*UTF8*$!\n" + serialize({"archiveVersion": 1, "classes": {}, "objectVersion": 60, "objects": objects, "rootObject": project_id}) + "\n", encoding="utf-8")

def buildable(parent, target, name):
    ET.SubElement(parent, "BuildableReference", {"BuildableIdentifier":"primary", "BlueprintIdentifier":target, "BuildableName":name, "BlueprintName":name.removesuffix(".xctest") if name.endswith("xctest") else "Shiyi", "ReferencedContainer":"container:Shiyi.xcodeproj"})

scheme = ET.Element("Scheme", {"LastUpgradeVersion":"1500", "version":"1.3"})
build = ET.SubElement(scheme, "BuildAction", {"parallelizeBuildables":"YES", "buildImplicitDependencies":"YES"})
entries = ET.SubElement(build, "BuildActionEntries")
for target, name, test_only in [(app_target,"Shiyi.app",False),(test_target,"ShiyiTests.xctest",True),(ui_target,"ShiyiUITests.xctest",True)]:
    entry = ET.SubElement(entries, "BuildActionEntry", {"buildForTesting":"YES", "buildForRunning":"NO" if test_only else "YES", "buildForProfiling":"NO" if test_only else "YES", "buildForArchiving":"NO" if test_only else "YES", "buildForAnalyzing":"YES"})
    buildable(entry, target, name)
test = ET.SubElement(scheme, "TestAction", {"buildConfiguration":"Debug", "selectedDebuggerIdentifier":"Xcode.DebuggerFoundation.Debugger.LLDB", "selectedLauncherIdentifier":"Xcode.IDEFoundation.Launcher.LLDB", "shouldUseLaunchSchemeArgsEnv":"YES"})
refs = ET.SubElement(test,"Testables")
buildable(ET.SubElement(refs,"TestableReference",{"skipped":"NO"}),test_target,"ShiyiTests.xctest")
buildable(ET.SubElement(refs,"TestableReference",{"skipped":"NO"}),ui_target,"ShiyiUITests.xctest")
buildable(ET.SubElement(test,"MacroExpansion"),app_target,"Shiyi.app")
launch = ET.SubElement(scheme, "LaunchAction", {"buildConfiguration":"Debug", "selectedDebuggerIdentifier":"Xcode.DebuggerFoundation.Debugger.LLDB", "selectedLauncherIdentifier":"Xcode.IDEFoundation.Launcher.LLDB", "launchStyle":"0", "useCustomWorkingDirectory":"NO", "ignoresPersistentStateOnLaunch":"NO", "debugDocumentVersioning":"YES", "debugServiceExtension":"internal", "allowLocationSimulation":"YES"})
buildable(ET.SubElement(launch,"BuildableProductRunnable",{"runnableDebuggingMode":"0"}),app_target,"Shiyi.app")
profile = ET.SubElement(scheme,"ProfileAction",{"buildConfiguration":"Release","shouldUseLaunchSchemeArgsEnv":"YES","savedToolIdentifier":"","useCustomWorkingDirectory":"NO","debugDocumentVersioning":"YES"})
buildable(ET.SubElement(profile,"BuildableProductRunnable",{"runnableDebuggingMode":"0"}),app_target,"Shiyi.app")
ET.SubElement(scheme,"AnalyzeAction",{"buildConfiguration":"Debug"})
ET.SubElement(scheme,"ArchiveAction",{"buildConfiguration":"Release","revealArchiveInOrganizer":"YES"})
scheme_path = PROJECT / "xcshareddata" / "xcschemes" / "Shiyi.xcscheme"
scheme_path.parent.mkdir(parents=True, exist_ok=True)
ET.indent(scheme)
ET.ElementTree(scheme).write(scheme_path, encoding="UTF-8", xml_declaration=True)
print(f"Generated project with {len(source_refs)} app Swift sources, unit tests and UI flow tests.")
