#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -swift-version 5 -O -parse-as-library NoiseLab/Core/*.swift NoiseLab/Audio/SoundLabels.swift Tests/*.swift -o .build/checks
.build/checks
python3 Scripts/localizations.py
