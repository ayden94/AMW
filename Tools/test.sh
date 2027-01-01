#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -warnings-as-errors -parse-as-library Sources/{Shared,Music,Controls,Hover}.swift \
    Tests/Geometry.swift -o .build/check-geometry
.build/check-geometry
swiftc -warnings-as-errors -parse-as-library Sources/WidgetRecovery.swift \
    Tests/WidgetRecoveryChecks.swift -o .build/check-widget-recovery
swiftc -warnings-as-errors -parse-as-library Tests/IdleWidget.swift -o .build/idle-widget
.build/check-widget-recovery .build/idle-widget
bash Tools/check-appearance.sh
