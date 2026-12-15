"""Static checks only. This does not compile Swift or run an iOS simulator."""
from pathlib import Path
import json
import plistlib
import re
import sys
import xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/".validation"/"python"))
import openstep_plist
from tree_sitter import Language, Parser
import tree_sitter_swift
from PIL import Image

parser=Parser(Language(tree_sitter_swift.language()))
swift_files=[path for directory in ["Shiyi","ShiyiTests","ShiyiUITests"] for path in sorted((ROOT/directory).glob("*.swift"))]
errors=[]
for path in swift_files:
    data=path.read_bytes()
    tree=parser.parse(data)
    if tree.root_node.has_error:
        def collect(node):
            if node.type=="ERROR" or node.is_missing:
                errors.append(f"{path.name}:{node.start_point.row+1}:{node.start_point.column+1} {node.type}")
            for child in node.children:
                collect(child)
        collect(tree.root_node)
assert not errors,"\n".join(errors)

project=openstep_plist.loads((ROOT/"Shiyi.xcodeproj"/"project.pbxproj").read_text(encoding="utf-8"))
objects=project["objects"]
assert project["rootObject"] in objects
reference_keys={"children","files","fileRef","buildConfigurationList","buildConfigurations","buildPhases","dependencies","target","targetProxy","containerPortal","remoteGlobalIDString","productReference","mainGroup","productRefGroup","targets"}
for ident,obj in objects.items():
    for key,value in obj.items():
        if key in reference_keys:
            for ref in value if isinstance(value,list) else [value]:
                assert ref in objects, f"Missing reference {ident}.{key}: {ref}"
app_target=next((ident for ident,obj in objects.items() if obj.get("isa")=="PBXNativeTarget" and obj.get("name")=="Shiyi"),None)
tests_target=next((ident for ident,obj in objects.items() if obj.get("isa")=="PBXNativeTarget" and obj.get("name")=="ShiyiTests"),None)
assert app_target and tests_target
ui_target=next((ident for ident,obj in objects.items() if obj.get("isa")=="PBXNativeTarget" and obj.get("name")=="ShiyiUITests"),None)
assert ui_target
refs={obj["path"] for obj in objects.values() if obj.get("isa")=="PBXFileReference"}
for file in swift_files:
    assert file.name in refs,f"Unreferenced source {file.name}"
for ident,obj in objects.items():
    if obj.get("isa")=="PBXNativeTarget":
        sources=next(objects[x] for x in obj["buildPhases"] if objects[x]["isa"]=="PBXSourcesBuildPhase")
        compiled={objects[objects[x]["fileRef"]]["path"] for x in sources["files"]}
        expected={p.name for p in (ROOT/obj["name"]).glob("*.swift")}
        assert compiled==expected,(obj["name"],compiled,expected)

scheme=ET.parse(ROOT/"Shiyi.xcodeproj"/"xcshareddata"/"xcschemes"/"Shiyi.xcscheme")
for buildable in scheme.findall(".//BuildableReference"):
    assert buildable.attrib["BlueprintIdentifier"] in {app_target,tests_target,ui_target}
manifest=plistlib.loads((ROOT/"Shiyi"/"PrivacyInfo.xcprivacy").read_bytes())
assert manifest["NSPrivacyTracking"] is False
assert manifest["NSPrivacyAccessedAPITypes"][0]["NSPrivacyAccessedAPIType"]=="NSPrivacyAccessedAPICategoryUserDefaults"
asset_root=ROOT/"Shiyi"/"Assets.xcassets"
image_sets=[]
for contents in asset_root.rglob("Contents.json"):
    catalog=json.loads(contents.read_text(encoding="utf-8"))
    for item in catalog.get("images",[]):
        if "filename" in item:
            path=contents.parent/item["filename"]
            assert path.is_file(),f"Missing image {path}"
            with Image.open(path) as image:
                image.verify()
            image_sets.append(contents.parent.stem)
with Image.open(asset_root/"AppIcon.appiconset"/"AppIcon.png") as image:
    assert image.size==(1024,1024) and image.mode=="RGB"
names=set(re.findall(r'imageName: "([^"]+)"',(ROOT/"Shiyi"/"MealCatalog.swift").read_text(encoding="utf-8")))
assert names<=set(image_sets),"Meal catalog references missing image assets"
assert "WKWebView" not in "".join(p.read_text(encoding="utf-8") for p in swift_files)
info=plistlib.loads((ROOT/"Shiyi"/"Info.plist").read_bytes())
assert info["NSAppTransportSecurity"]=={"NSAllowsLocalNetworking":True},"No global transport security bypass"
assert info["NSLocalNetworkUsageDescription"]
assert "URLSession" not in "".join(p.read_text(encoding="utf-8") for p in (ROOT/"Shiyi").glob("*.swift") if p.name not in {"Assistant.swift","RecipeDatabase.swift","Weather.swift"}),"Network calls are limited to chat, catalog updates and the opt-in weather client"
assert info["NSLocationWhenInUseUsageDescription"] and info["NSLocationDefaultAccuracyReduced"] is True
assert "NSLocationAlwaysAndWhenInUseUsageDescription" not in info and "location" not in info.get("UIBackgroundModes",[])
for filename in ("RecipeCatalog.json","FoodCatalog.json","DataSources.txt"):
    assert filename in refs and (ROOT/"Shiyi"/filename).is_file(),f"Missing bundled catalog resource {filename}"
assert info["ShiyiAssistantServiceURL"]=="$(SHIYI_ASSISTANT_SERVICE_URL)"
report={"swift_syntax_files_passed":len(swift_files),"xcode_object_references_passed":len(objects),"bundled_image_sets_passed":len(image_sets),"shared_scheme":"passed","privacy_plist":"passed","native_build":"not_run_no_macos_or_xcode","xctest":"not_run_no_macos_or_xcode","simulator":"not_run_no_macos_or_xcode"}
(ROOT/".validation").mkdir(exist_ok=True)
(ROOT/".validation"/"report.json").write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding="utf-8")
print(json.dumps(report,indent=2))
