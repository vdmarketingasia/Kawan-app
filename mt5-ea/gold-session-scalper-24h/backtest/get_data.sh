#!/usr/bin/env bash
# Downloads free XAUUSD 1-minute bars (histdata.com, EST time, BID prices) for 2021 - 2026 into data/m1.
# Usage: bash get_data.sh      then: python3 defaults_test.py   or   python3 tweak_tests.py
set -e
cd "$(dirname "$0")"; mkdir -p data/zip data/m1; cd data/zip
get() { # $1 year, $2 datemonth, $3 url part
  u="https://www.histdata.com/download-free-forex-historical-data/?/ascii/1-minute-bar-quotes/xauusd/$3"
  curl -s -c cj -b cj "$u" -o p.html
  tk=$(grep -o 'id="tk" value="[^"]*"' p.html | head -1 | sed 's/.*value="//;s/"//')
  curl -s -c cj -b cj -e "$u" https://www.histdata.com/get.php --data-urlencode "tk=$tk" --data-urlencode "date=$1" \
       --data-urlencode "datemonth=$2" -d platform=ASCII -d timeframe=M1 -d fxpair=XAUUSD -o "xau_$2.zip"
  echo "downloaded $2"; sleep 2
}
for y in 2021 2022 2023 2024 2025; do get $y $y $y; done
for m in 01 02 03 04 05 06 07 08 09 10 11 12; do get 2026 2026$m 2026/$m; done
for z in xau_*.zip; do unzip -o -q -d ../m1 "$z" || true; done
rm -f ../m1.pkl; ls ../m1
