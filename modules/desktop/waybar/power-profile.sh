profiles=$(powerprofilesctl list | sed -n 's/^[* ] \([a-z-]*\):$/\1/p')
active=$(powerprofilesctl get)
current=$(grep -nx "$active" <<<"$profiles" | cut -d: -f1)
# walker's --current only italicizes the row, so also mark it in the label.
labels=$(awk -v a="$active" '$0 == a { $0 = $0 " ✓" } 1' <<<"$profiles")
choice=$(
  walker --dmenu --nosearch --minheight 1 --current "$current" \
    --placeholder "Power profile" <<<"$labels"
) || exit 0
choice=${choice%% *}
if [[ -n $choice ]]; then
  powerprofilesctl set "$choice"
fi
