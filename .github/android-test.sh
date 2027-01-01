#!/bin/bash
# Starts the app with made-up channels, takes pictures, and checks that data survives.
P=com.subcount.viewer
adb() { timeout 60 "$(which adb)" "$@" < /dev/null; }
# Sent after every step, because stopping the emulator sometimes never ends.
send() { (cd out && rm -rf .git && git init -q -b android-out && git add . && git -c user.name=build -c user.email=build@localhost commit -qm "tested: $1" && timeout 60 git push -qf "$TO" android-out; rm -rf .git); }
shot() { sleep "$2"; adb exec-out screencap -p > out/$1.png; }
prefs() { adb shell run-as $P cat shared_prefs/subcount.xml; }
adb install -r android/app/build/outputs/apk/debug/app-debug.apk
adb logcat -c
adb shell am start -W -n $P/.IconRed; shot tour 12
adb shell am force-stop $P
python3 - <<'PY'
import json,html
ch=[dict(id='UC'+c*22,name=n,pic='https://avatars.githubusercontent.com/u/%d?s=240'%p,subs=s,views=s*90) for c,n,s,p in (('a','Harbor Kitchen',1430000,9919),('b','Night Trains',2010,1342004),('d','Pixel Forge',89400,69631),('e','Tiny Farm',560,14957082))]
s=dict(rev=5,seen=True,key='test',fmt='exact',mine=ch,goals={'UC'+'a'*22+'subs':{'n':1500000}},looks={'UC'+'a'*22:{'tint':'#000000','col':'#22e0ff>#ff3d9a','font':'round','glow':True},'UC'+'b'*22:{'col':'#ffd60a>#ff3d7f','font':'chalk','tint':'#6b35c9'}},theme={'bar':'ring','barCol':'count','clock':True,'move':False})
open('/tmp/p.xml','w').write("<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map><string name=\"state\">"+html.escape(json.dumps(s))+"</string></map>\n")
PY
adb push /tmp/p.xml /data/local/tmp/p.xml && adb shell "cat /data/local/tmp/p.xml | run-as $P sh -c 'mkdir -p shared_prefs; cat > shared_prefs/subcount.xml'"
adb shell am start -W -n $P/.IconRed; shot home 9
send home
adb shell am start -W -n $P/.DrawActivity; shot cards 9; send cards
echo "before: $(prefs | grep -o 'rev&quot;:[0-9]*' | head -1)" > out/test.txt
adb shell am force-stop $P; adb shell am start -W -n $P/.IconRed; sleep 7
echo "after: $(prefs | grep -o 'rev&quot;:[0-9]*' | head -1) channels: $(prefs | grep -o 'UC[a-z]*&quot;,&quot;name' | wc -l)" >> out/test.txt
send data
adb shell am start -W -n $P/.MainActivity --esa open UCaaaaaaaaaaaaaaaaaaaaaa; shot live 7
adb shell input keyevent BACK; sleep 1; adb shell input keyevent BACK; sleep 1; shot back 1; send part
adb shell am start -W -n $P/.MainActivity -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT "https://youtu.be/abc"; shot shared 4
adb shell am start -W -n $P/.MainActivity --esa open UCaaaaaaaaaaaaaaaaaaaaaa,UCbbbbbbbbbbbbbbbbbbbbbb; shot versus 6
adb logcat -d | grep -E "AndroidRuntime|chromium.*(Uncaught|ERROR:CONSOLE)|$P.*(FATAL|Exception)" | tail -60 > out/logcat.txt
send done
exit 0
