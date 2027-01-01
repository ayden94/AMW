#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -warnings-as-errors -parse-as-library Sources/{Shared,Music,Controls,Hover}.swift \
    Tests/Geometry.swift -o .build/check-geometry
.build/check-geometry
bash Tools/check-appearance.sh
