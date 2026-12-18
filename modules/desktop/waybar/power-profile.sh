# Talk to power-profiles-daemon with busctl. powerprofilesctl is a Python
# script that takes ~100 ms to start, which delayed the menu.
ppd=(org.freedesktop.UPower.PowerProfiles /org/freedesktop/UPower/PowerProfiles org.freedesktop.UPower.PowerProfiles)
active=$(busctl -j get-property "${ppd[@]}" ActiveProfile | jq -r .data)
profiles=$(busctl -j get-property "${ppd[@]}" Profiles | jq -r '.data[].Profile.data')
current=$(grep -nx "$active" <<<"$profiles" | cut -d: -f1)
# walker's --current only italicizes the row, so also mark it in the label.
labels=$(awk -v a="$active" '$0 == a { $0 = $0 " ✓" } 1' <<<"$profiles")
choice=$(
  walker --dmenu --nosearch --minheight 1 --current "$current" \
    --placeholder "Power profile" <<<"$labels"
) || exit 0
choice=${choice%% *}
if [[ -n $choice ]]; then
  busctl set-property "${ppd[@]}" ActiveProfile s "$choice"
fi
