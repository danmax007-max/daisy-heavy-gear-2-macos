#!/bin/bash
cd /Users/danmax/HG2_Recomp_Work/HeavyGear2_Extracted || exit 1

read -r -p "Enable Metal Performance HUD? [y/N]: " ans
case "$ans" in
    [yY]|[yY][eE][sS])
        export MTL_HUD_ENABLED=1
        echo "Metal HUD: ON"
        ;;
    *)
        unset MTL_HUD_ENABLED
        echo "Metal HUD: OFF"
        ;;
esac

exec /Users/danmax/HG2_Recomp_Work/Output/"Heavy Gear 2.app"/Contents/MacOS/HeavyGear2
