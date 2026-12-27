"""Validate translations and format placeholders without a simulator."""
import collections
import json
import pathlib
import re
import subprocess
import sys

def read_table(path):
    return json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", str(path)]))

def slots(text):
    return collections.Counter(re.findall(r"%[a-zA-Z@]", text))

locales = ["en", "ja", "zh-Hant", "zh-Hans"]
for name, count in [("Localizable", 141), ("InfoPlist", 2), ("SoundSources", 314)]:
    reference = {}
    for locale in locales:
        file = pathlib.Path("NoiseLab", locale + ".lproj", name + ".strings")
        data = read_table(file)
        for app in sys.argv[1:]:
            built = pathlib.Path(app, file.parent.name, file.name)
            if data != read_table(built):
                raise ValueError(f"Built resources differ from source in {built}")
        if len(data) < count or any(not value.strip() for value in data.values()):
            raise ValueError(f"Missing localizations in {file}")
        if reference and reference.keys() != data.keys():
            raise ValueError(f"Mismatched keys in {file}: {reference.keys() ^ data.keys()}")
        for key, value in data.items():
            if slots(key) != slots(value):
                raise ValueError(f"Bad format string for {key} in {file}")
        reference = data
    print(f"PASS   {name}: {len(reference)} entries in {len(locales)} languages")
    if name == "Localizable":
        keys = set()
        for path in pathlib.Path("NoiseLab").rglob("*.swift"):
            keys.update(re.findall(r'\bL\("([^"]+)"\)', path.read_text()))
        missing = keys - reference.keys()
        if missing:
            raise ValueError(f"UI strings missing from all languages: {sorted(missing)}")
