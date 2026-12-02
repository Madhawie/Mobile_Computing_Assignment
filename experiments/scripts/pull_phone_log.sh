#!/bin/sh
# Copies the phone's sync log (saved with "Save results (CSV)" on the tester screen)
# to experiments/data/<name>.csv. Needs a debug build and adb (Android SDK platform-tools).
#   sh experiments/scripts/pull_phone_log.sh e1_data_volume
set -e
name="${1:?usage: pull_phone_log.sh <name>}"
out="experiments/data/${name}.csv"
mkdir -p experiments/data
adb exec-out run-as lk.littlebloom.little_bloom cat databases/exports/sync_log.csv > "$out"
echo "saved $(($(wc -l < "$out") - 1)) runs to $out"
