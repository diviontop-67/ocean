"""Prepare a separate, offline Studio QA copy of a local XML place; never deploy or publish."""
import argparse
import xml.etree.ElementTree as ET
from pathlib import Path


NAMES = ("HudAtlasPage1", "HudAtlasPage2",
         *(f"HudAtlasPayload1_{i}" for i in range(1, 5)),
         *(f"HudAtlasPayload2_{i}" for i in range(1, 4)))


def unique_child(parent, name, klass):
    matches = [x for x in parent.findall("Item") if x.findtext("Properties/string[@name='Name']") == name]
    if len(matches) != 1 or matches[0].get("class") != klass:
        raise ValueError(f"Missing or ambiguous {klass}: {name}")
    return matches[0]


def service(root, klass):
    hits = [x for x in root.findall("Item") if x.get("class") == klass]
    if len(hits) != 1 or hits[0].findtext("Properties/string[@name='Name']") not in (None, klass):
        raise ValueError(f"Missing or ambiguous service: {klass}")
    return hits[0]


def prepare(source, destination, repo):
    source, destination = Path(source).resolve(), Path(destination).resolve()
    if (source == destination or source.suffix.lower() != ".rbxlx"
            or not destination.name.lower().endswith(".private-hud-qa.rbxlx") or destination.exists()):
        raise ValueError("Choose a new *.private-hud-qa.rbxlx path; the input is not overwritten.")
    tree = ET.parse(source)
    root = tree.getroot()
    if root.tag != "roblox":
        raise ValueError("Expected a Roblox XML place.")
    server = unique_child(service(root, "ServerScriptService"), "OverhaulWorldServer", "Folder")
    shared = unique_child(service(root, "ReplicatedStorage"), "OverhaulUI", "Folder")
    unique_child(shared, "HudAtlasManifest", "ModuleScript")
    refs = {i.get("referent") for i in root.iter("Item")}
    for index, name in enumerate(NAMES, 1):
        if any(i.findtext("Properties/string[@name='Name']") == name for i in shared.findall("Item")):
            raise ValueError("QA atlas already present in replicated storage")
        original = unique_child(server, name, "ModuleScript")
        code = original.find("Properties/ProtectedString[@name='Source']")
        expected = (Path(repo) / "src/overhaul_ui" / f"{name}.luau").read_text(encoding="utf-8")
        if code is None or code.text != expected:
            raise ValueError(f"Unexpected or unavailable atlas bytes: {name}")
        ref = f"RBXPrivateHudAtlas{index}"
        if ref in refs:
            raise ValueError("QA referent collision")
        node = ET.SubElement(shared, "Item", {"class": "ModuleScript", "referent": ref})
        props = ET.SubElement(node, "Properties")
        ET.SubElement(props, "string", {"name": "Name"}).text = name
        ET.SubElement(props, "ProtectedString", {"name": "Source"}).text = expected
    # No disk output until all nine exact artifacts and container identities pass.
    # Exclusive creation also protects against a race with another writer.
    with destination.open("xb") as f:
        tree.write(f, encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("source", type=Path)
    p.add_argument("destination", type=Path)
    args = p.parse_args()
    prepare(args.source, args.destination, Path(__file__).resolve().parents[1])
