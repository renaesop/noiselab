#!/bin/bash
# Point at the screenshots folder from the NoiseLab-Simulator artifact.
set -euo pipefail
input="$(cd "${1:?Pass the screens directory}" && pwd)"
cd "$(dirname "$0")/.."
for language in zh-Hans zh-Hant ja en; do
  swift Scripts/Screenshots.swift "$input/$language"
done
