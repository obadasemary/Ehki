# all.sh : checks the colours, writes the icons and draws every picture
cd "$(dirname "$0")"; python3 check.py | tail -1 || exit 1; python3 strings.py; node icons.js
d() { bash shot.sh "$1" "$2" & [ $(( ++i % 5 )) = 0 ] && wait; }
i=0; d 01-icon show=icon; d 02-dock-and-menu-bar show=dock; d 03-edge-mark show=edge; d 04-motion "show=motion&mode=dark"; d 06-theme-picker show=picker; wait
W=1180 H=4200 bash shot.sh 05-all-themes show=themes
n=10; for s in home history numbers words first1 first2; do for m in light dark; do d $n-$s-$m "show=$s&mode=$m"; done; n=$((n+1)); done
d 16-home-english "show=home&lang=en"; d 17-home-german "show=home&lang=de"
n=20; for t in nabra sand solarized; do for s in settings1 settings2 pill; do for m in light dark; do d $n-$s-$t-$m "show=$s&theme=$t&mode=$m"; done; n=$((n+1)); done; done; wait
