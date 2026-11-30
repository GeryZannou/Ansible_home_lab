#!/usr/bin/bash
# Using Environment Variables instead of hardcoded paths
LOG=${LOG_FILE:-/var/log/sys_monitor.log}
INTERVAL=${MONITOR_INTERVAL:-60}

while true; do
  echo "$(date): CPU Load: $(uptime | awk '{print $10}') | Memory: $(free -m | awk '/Mem:/ {print $3"MB/"$2"MB"}')" >> "$LOG"
  sleep "$INTERVAL"
done