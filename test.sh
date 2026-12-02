#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build
xcrun swiftc -module-cache-path build/module-cache Rates.swift RateChecks.swift -o build/rate-checks
build/rate-checks
xcrun swiftc -module-cache-path build/module-cache Appearance.swift AppearanceChecks.swift -o build/appearance-checks
build/appearance-checks
xcrun swiftc -swift-version 5 -module-cache-path build/module-cache Rates.swift Credentials.swift Client.swift ConnectionChecks.swift -o build/connection-checks
build/connection-checks
app="build/oMLX Monitor.app/Contents/MacOS/OMLXMonitor"
if [[ -x "$app" ]]; then
    result=0
    printf '%s' fixture | "$app" --set-monitor-key-stdin 0 > /dev/null || result=$?
    [[ "$result" == 1 ]]
    echo "已验证 App 内真实标准输入入口及无效端口处理。"
fi
