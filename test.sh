#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build
xcrun swiftc -module-cache-path build/module-cache Rates.swift RateChecks.swift -o build/rate-checks
build/rate-checks
xcrun swiftc -module-cache-path build/module-cache Appearance.swift AppearanceChecks.swift -o build/appearance-checks
build/appearance-checks
