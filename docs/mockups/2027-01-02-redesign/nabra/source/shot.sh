# shot.sh name "query" : draws one picture into the parent folder
cd "$(dirname "$0")"; P=$(mktemp -d); O=${OUT:-..}; W=${W:-936}
perl -e 'alarm 60; exec @ARGV' "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --user-data-dir="$P" --hide-scrollbars --allow-file-access-from-files --default-background-color=00000000 --force-device-scale-factor=${DPR:-1.6} --window-size=${W},${H:-2600} --virtual-time-budget=2000 --screenshot="$P/a.png" "file://$PWD/index.html?$2" >/dev/null 2>&1
${PY:-python3} crop.py "$P/a.png" "$O/$1.png"; rm -rf "$P"
