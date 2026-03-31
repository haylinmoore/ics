#!/usr/bin/env bash
set -euo pipefail

OUT_DIR="${1:?Usage: $0 <output-dir>}"
OUT_FILE="$OUT_DIR/iana-assignments.ics"

IPV6_URL="https://www.iana.org/assignments/ipv6-unicast-address-assignments/ipv6-unicast-address-assignments.csv"
AS_URL="https://www.iana.org/assignments/as-numbers/as-numbers-2.csv"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

curl -sS -o "$TMP_DIR/ipv6.csv" "$IPV6_URL"
curl -sS -o "$TMP_DIR/as.csv" "$AS_URL"

# Each awk script outputs lines of: YYYYMMDD<TAB>VEVENT-block
# We collect all events, sort by date, then wrap in VCALENDAR.

EVENTS_FILE="$TMP_DIR/events.tsv"
> "$EVENTS_FILE"

# --- IPv6 unicast address assignments ---
# Columns: Prefix,Designation,Date,WHOIS,RDAP,Status,Note
# Designation = RIR name (APNIC, ARIN, RIPE NCC, etc.)
awk -F',' '
{ gsub(/\r/, "") }
NR == 1 { next }
{
    prefix = $1
    designation = $2
    date = $3
    status = $6

    if (date == "" || date !~ /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/) next

    sort_date = date
    gsub(/-/, "", sort_date)

    uid_prefix = prefix
    gsub(/[:\/ ]/, "-", uid_prefix)

    gsub(/^[ \t]+|[ \t]+$/, "", prefix)
    gsub(/^[ \t]+|[ \t]+$/, "", designation)
    gsub(/^[ \t]+|[ \t]+$/, "", status)

    # Output: sort_date <TAB> multi-line VEVENT block (newlines escaped as \\n for sorting)
    evt = "BEGIN:VEVENT\\r\\n"
    evt = evt "DTSTART;VALUE=DATE:" sort_date "\\r\\n"
    evt = evt "SUMMARY:IPv6: " prefix " \\xe2\\x80\\x94 " designation " (" status ")\\r\\n"
    evt = evt "DESCRIPTION:Prefix: " prefix "\\\\nRIR: " designation "\\\\nStatus: " status "\\r\\n"
    evt = evt "UID:ipv6-" uid_prefix "@haylinmoore-ics\\r\\n"
    evt = evt "END:VEVENT"

    printf "%s\t%s\n", sort_date, evt
}
' "$TMP_DIR/ipv6.csv" >> "$EVENTS_FILE"

# --- AS numbers (32-bit registry) ---
# Columns: Number,Description,WHOIS,RDAP,Reference,Registration Date
# Description contains the RIR, e.g. "Assigned by APNIC"
awk -F',' '
{ gsub(/\r/, "") }
NR == 1 { next }
{
    number = $1
    description = $2
    date = $6

    gsub(/^[ \t]+|[ \t]+$/, "", number)
    gsub(/^[ \t]+|[ \t]+$/, "", description)
    gsub(/^[ \t]+|[ \t]+$/, "", date)

    if (date == "" || date !~ /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/) next

    rir = description
    if (match(description, /Assigned by (.+)/, arr)) {
        rir = arr[1]
    }

    sort_date = date
    gsub(/-/, "", sort_date)

    uid_num = number
    gsub(/[^0-9a-zA-Z-]/, "-", uid_num)

    evt = "BEGIN:VEVENT\\r\\n"
    evt = evt "DTSTART;VALUE=DATE:" sort_date "\\r\\n"
    evt = evt "SUMMARY:AS " number " \\xe2\\x80\\x94 " rir "\\r\\n"
    evt = evt "DESCRIPTION:AS Number Range: " number "\\\\nRIR: " rir "\\\\nDescription: " description "\\r\\n"
    evt = evt "UID:as-" uid_num "@haylinmoore-ics\\r\\n"
    evt = evt "END:VEVENT"

    printf "%s\t%s\n", sort_date, evt
}
' "$TMP_DIR/as.csv" >> "$EVENTS_FILE"

# Sort events by date, then expand the escaped VEVENT blocks
{
    cat <<'HEADER'
BEGIN:VCALENDAR
VERSION:2.0
PRODID:-//haylinmoore/ics//IANA Assignments//EN
X-WR-CALNAME:IANA Assignments
HEADER

    sort -t$'\t' -k1,1 "$EVENTS_FILE" | cut -f2- | while IFS= read -r line; do
        printf '%b\n' "$line"
    done

    echo "END:VCALENDAR"
} > "$OUT_FILE"

event_count=$(grep -c 'BEGIN:VEVENT' "$OUT_FILE" || true)
echo "Generated $event_count events in $OUT_FILE"
