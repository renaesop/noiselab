"""Validate translations and format placeholders without a simulator."""
import collections
import json
import pathlib
import re
import subprocess

locales = ["en", "ja", "zh-Hant", "zh-Hans"]
for name, count in [("Localizable", 182), ("InfoPlist", 2)]:
    reference = {}
    for locale in locales:
        file = pathlib.Path("NoiseLab", locale + ".lproj", name + ".strings")
        data = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", str(file)]))
        if len(data) < count or any(not value.strip() for value in data.values()):
            raise ValueError(f"Missing localizations in {file}")
        if reference and reference.keys() != data.keys():
            raise ValueError(f"Mismatched keys in {file}: {reference.keys() ^ data.keys()}")
        for key, value in data.items():
            def slots(text):
                return collections.Counter(re.findall(r"%[a-zA-Z@]", text))
            if slots(key) != slots(value):
                raise ValueError(f"Bad format string for {key} in {file}")
        reference = data
    print(f"PASS   {name}: {len(reference)} entries in {len(locales)} languages")
