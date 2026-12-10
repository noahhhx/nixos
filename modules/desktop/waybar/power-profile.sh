profiles=$(powerprofilesctl list | sed -n 's/^[* ] \([a-z-]*\):$/\1/p')
current=$(grep -nx "$(powerprofilesctl get)" <<<"$profiles" | cut -d: -f1)
choice=$(
  walker --dmenu --nosearch --minheight 1 --current "$current" \
    --placeholder "Power profile" <<<"$profiles"
) || exit 0
if [[ -n $choice ]]; then
  powerprofilesctl set "$choice"
fi
