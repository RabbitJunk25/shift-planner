#!/bin/bash
# Runs the app in an iPhone simulator, with a few taps, and keeps pictures and answers in out/
APP=$1; ID=com.rabbitjunk25.shift
DEV=$(xcrun simctl list devices available | grep -E "iPhone 1[78] Pro Max" | tail -1 | grep -oE "[0-9A-F-]{36}")
[ -z "$DEV" ] && DEV=$(xcrun simctl list devices available | grep iPhone | tail -1 | grep -oE "[0-9A-F-]{36}")
xcrun simctl list devices available | grep "$DEV"
xcrun simctl bootstatus "$DEV" -b >/dev/null
xcrun simctl install "$DEV" "$APP"
xcrun simctl privacy "$DEV" grant location $ID
xcrun simctl location "$DEV" set -29.86,31.03
run(){ # name, wait, script
  xcrun simctl terminate "$DEV" $ID 2>/dev/null
  D=$(xcrun simctl get_app_container "$DEV" $ID data); rm -f "$D/Documents/check.txt"
  SIMCTL_CHILD_SHIFT_CHECK="$3" xcrun simctl launch "$DEV" $ID >/dev/null
  sleep "$2"; xcrun simctl io "$DEV" screenshot "out/$1.png" 2>/dev/null
  echo "== $1: $(cat "$D/Documents/check.txt" 2>/dev/null || echo 'no answer yet')"
}
W='const W=t=>new Promise(r=>setTimeout(r,t)),$=s=>document.querySelector(s);'
run warm 25 "$W return 'started'"
run month 9 "$W await W(800);\$('#shiftbtn').click();await W(500);\$('[data-n=\"3\"]').click();await W(900);const k=\$('.month:not([aria-hidden]) .today')?.parentElement?.dataset.k;const d=\$('.month:not([aria-hidden]) [data-k=\"2027-01-06\"],.month:not([aria-hidden]) [data-k]');d.click();await W(500);\$('#daytypes [data-t=Sick]').click();await W(900);return JSON.stringify([innerWidth,innerHeight,screen.height,document.querySelector('header').getBoundingClientRect().top,innerHeight-document.querySelector('main').getBoundingClientRect().bottom,getComputedStyle(document.documentElement).getPropertyValue('--gap'),document.fonts.check('600 20px Unbounded'),document.fonts.check('500 20px Figtree'),localStorage['leave-dates'],localStorage.shift])"
sleep 4
run reopened 8 "$W await W(500);\$('[data-v=summary]').click();await W(700);return JSON.stringify([localStorage['leave-dates'],\$('#title').textContent])"
run year 7 "$W await W(500);\$('[data-v=year]').click();return 'ok'"
run backup 10 "$W await W(500);\$('[data-v=summary]').click();await W(500);\$('#bsave').click();await W(1500);return 'tapped'"
run weather 16 "$W await W(500);\$('#menu').click();await W(500);\$('#wchange')?.click();\$('#wgps').click();await W(9000);return JSON.stringify([\$('#wplace').textContent,\$('#wdays').innerText.slice(0,80),\$('#wfound').textContent])"
run sharing 14 "$W await W(500);\$('.month:not([aria-hidden]) .mshare').click();await W(500);\$('#shareyear').click();await W(300);\$('#sharego').click();await W(6000);return \$('#sharenote').textContent"
