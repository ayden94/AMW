#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(bash Tools/version.sh)
awk -v heading="## $version" '
    /^## / {
        if (current) exit
        current = ($0 == heading)
        next
    }
    current && (found || NF) {
        if ($0 ~ /^- .+/) found = 1
        print
    }
    END { if (!found) exit 1 }
' CHANGELOG.md
