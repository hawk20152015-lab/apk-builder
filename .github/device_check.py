#!/usr/bin/env python3
"""يشغّل الـ APK النهائي على تابلت أندرويد وهمي، يمر على كل الشاشات،
ويحفظ صورة لكل شاشة وتقرير بيه شنو نجح وشنو فشل.

الاستخدام: device_check.py Sadeeqi.apk مجلد_النتائج
"""
import json
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

APK, OUT = sys.argv[1], sys.argv[2]
PKG = "com.omarkareem.sadeeqi"
os.makedirs(OUT, exist_ok=True)
results = []
shots = 0


def adb(*args, timeout=90, binary=False):
    try:
        p = subprocess.run(["adb", *args], capture_output=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return b"" if binary else "TIMEOUT"
    if binary:
        return p.stdout
    return (p.stdout + p.stderr).decode("utf-8", "replace")


def shell(cmd, **kw):
    return adb("shell", cmd, **kw)


def shot(name):
    global shots
    shots += 1
    data = adb("exec-out", "screencap", "-p", binary=True)
    with open(f"{OUT}/{shots:02d}_{name}.png", "wb") as f:
        f.write(data)


def nodes():
    """كل العناصر الظاهرة: (النص، الحدود)."""
    for _ in range(4):
        shell("rm -f /sdcard/w.xml")
        adb("shell", "uiautomator", "dump", "/sdcard/w.xml")
        raw = adb("exec-out", "cat", "/sdcard/w.xml", binary=True)
        if raw.startswith(b"<?xml"):
            try:
                root = ET.fromstring(raw)
            except ET.ParseError:
                continue
            out = []
            for n in root.iter("node"):
                t = "\n".join(x for x in (n.get("text"), n.get("content-desc"), n.get("hint")) if x)
                m = re.findall(r"-?\d+", n.get("bounds", ""))
                if t and len(m) == 4:
                    out.append((t, tuple(map(int, m))))
            return out
        time.sleep(1)
    return []


def area(b):
    return max(0, b[2] - b[0]) * max(0, b[3] - b[1])


def find(text, ns=None, exact=False):
    ns = nodes() if ns is None else ns
    hit = [n for n in ns if any(line.strip() == text for line in n[0].split("\n")) and area(n[1]) > 0]
    if not hit and not exact:
        hit = [n for n in ns if text in n[0] and area(n[1]) > 0]
    return min(hit, key=lambda n: area(n[1])) if hit else None


def system_dialog(ns):
    """نوافذ النظام نفسه (مو تطبيقنا) اللي تطلع بأول تشغيل للمحاكي."""
    for t in ("Wait", "Got it", "OK"):
        n = find(t, ns, exact=True)
        if n:
            print("system dialog:", [x[0] for x in ns][:6], flush=True)
            tap_node(n)
            time.sleep(1)
            return


def wait_for(text, timeout=40, exact=False):
    end = time.time() + timeout
    ns = []
    while time.time() < end:
        ns = nodes()
        n = find(text, ns, exact)
        if n:
            return n
        system_dialog(ns)
        time.sleep(0.7)
    print(f"!! ما لگيت: {text} | الظاهر:", [x[0] for x in ns][:25], flush=True)
    return None


def tap_node(n):
    x1, y1, x2, y2 = n[1]
    shell(f"input tap {(x1 + x2) // 2} {(y1 + y2) // 2}")


def tap(text, timeout=30, exact=False):
    n = wait_for(text, timeout, exact)
    if not n:
        raise RuntimeError(f"ما لگيت زر: {text}")
    tap_node(n)


def need(text, timeout=40, exact=False):
    if not wait_for(text, timeout, exact):
        raise RuntimeError(f"ما ظهر: {text}")


def back():
    shell("input keyevent KEYCODE_BACK")
    time.sleep(1.5)


def launch():
    return shell(f"am start -W -n {PKG}/.MainActivity")


def step(name):
    def deco(fn):
        t = time.time()
        try:
            info = fn() or ""
            ok = True
        except Exception as e:  # نكمل باقي الشاشات حتى لو وحدة فشلت
            info, ok = str(e), False
            shot("FAIL_" + fn.__name__)
        results.append({"step": name, "ok": ok, "info": str(info), "sec": round(time.time() - t, 1)})
        print(("PASS " if ok else "FAIL ") + name, info, flush=True)
        return fn
    return deco


def home():
    """نرجع للرئيسية من أي شاشة (وإذا ما گدرنا نفتح التطبيق من جديد)."""
    try:
        for _ in range(4):
            if find("إنهاء الجلسة"):
                return
            back()
        shell(f"am force-stop {PKG}")
        launch()
        tap("Ali", 60, exact=True)
        need("إنهاء الجلسة")
    except Exception as e:
        print("!! home:", e, flush=True)


# ---------- تجهيز الجهاز ----------
print(adb("install", "-r", APK, timeout=300), flush=True)
shell("wm size 1280x800")
shell("wm density 160")
shell("settings put system screen_off_timeout 1800000")
shell("settings put secure show_ime_with_hard_keyboard 1")
shell("svc wifi disable")
shell("svc data disable")
shell("logcat -G 16M")
shell("logcat -c")
time.sleep(4)


@step("يفتح بدون إنترنت")
def start():
    o = launch()
    need("طفل جديد", 120)
    time.sleep(2)
    shot("start")
    m = re.search(r"TotalTime: (\d+)", o)
    return f"وقت الفتح {m.group(1)} ms" if m else o


@step("إضافة طفل وبدء جلسة")
def add_child():
    tap("طفل جديد")
    need("اسم الطفل")
    time.sleep(2)
    shell("input text Ali")
    time.sleep(1.5)
    shot("dialog_keyboard")
    tap("حفظ", exact=True)
    need("إنهاء الجلسة")
    time.sleep(1.5)
    shot("home")


@step("الروتين المصوّر: 6 خطوات")
def routine():
    tap("الروتين", exact=True)
    need("روتين الصبح")
    shot("routine_pick")
    tap("روتين الصبح")
    need("1. ")
    time.sleep(3)
    shot("routine_steps")
    for i in range(1, 7):
        tap(f"{i}. ")
        time.sleep(2.2)
        if i == 3:
            shot("routine_half")
    need("روتين ثاني")
    shot("routine_done")


home()


@step("دوري ودورك: 5 جولات")
def turns():
    tap("دوري ودورك", exact=True)
    for i in range(5):
        need("دورك أنت", 40)
        if i == 0:
            shot("turns_child")
        tap("نجمة", exact=True)
        time.sleep(1)
    need("نلعب مرة ثانية", 40)
    shot("turns_done")


home()


@step("المشاعر: سهل وأصعب")
def emotions():
    adj = {"الفرحان": "فرحان", "الزعلان": "زعلان", "الخايف": "خايف", "العصبي": "عصبي"}
    tap("المشاعر", exact=True)
    need("وين الوجه", 40)
    shot("emotions_easy")
    tap("أصعب", exact=True)
    time.sleep(2)
    done = 0
    for i in range(6):
        n = wait_for("وين الوجه", 40)
        if not n:
            break
        if i == 0:
            shot("emotions_hard")
        name = next((v for k, v in adj.items() if k in n[0]), None)
        if not name:
            break
        tap(name, exact=True)
        time.sleep(1.2)
        if i == 0:
            shot("emotions_right")
        done += 1
        time.sleep(3.5)
    need("نلعب مرة ثانية", 40)
    shot("emotions_done")
    return f"{done} جولات"


home()


@step("مؤقت التركيز")
def focus():
    tap("التركيز", exact=True)
    need("5 دقايق")
    shot("focus_pick")
    tap("2 دقايق", exact=True)
    time.sleep(8)
    shot("focus_running")
    n = wait_for("إنهاء", 20, exact=True)
    if not n:
        raise RuntimeError("ما لگيت زر إنهاء")
    tap_node(n)
    need("5 دقايق")


home()


@step("ركن الهدوء")
def calm():
    tap("ركن الهدوء", exact=True)
    time.sleep(6)
    shot("calm_in")
    time.sleep(4)
    shot("calm_out")
    time.sleep(8)
    back()
    need("إنهاء الجلسة")


home()


@step("منطقة الكبار: التقرير والإعدادات")
def adult():
    n = wait_for("للكبار")
    x1, y1, x2, y2 = n[1]
    x, y = (x1 + x2) // 2, (y1 + y2) // 2
    shell(f"input swipe {x} {y} {x} {y} 3700")
    need("للأخصائي والأهل")
    time.sleep(1)
    shot("adult_report")
    ns = nodes()
    tap("الأطفال")
    need("إضافة طفل")
    shot("adult_children")
    tap("الإعدادات")
    need("سرعة الكلام")
    shot("adult_settings")
    back()
    report = " | ".join(t.replace("\n", " ") for t, _ in ns)
    for want in ("الجلسات", "تمارين مكتملة"):
        if want not in report:
            raise RuntimeError(f"التقرير ناقص: {want}")
    return report[:400]


@step("البيانات تبقى بعد إغلاق التطبيق")
def persist():
    shell(f"am force-stop {PKG}")
    time.sleep(1)
    launch()
    need("Ali", 60, exact=True)
    shot("after_restart")


def sized(name, w, h, dpi):
    shell(f"am force-stop {PKG}")
    shell(f"wm size {w}x{h}")
    shell(f"wm density {dpi}")
    time.sleep(3)
    launch()
    tap("Ali", 60, exact=True)
    need("إنهاء الجلسة")
    time.sleep(1.5)
    shot(f"{name}_home")
    tap("الروتين", exact=True)
    tap("روتين الصبح")
    need("1. ")
    time.sleep(3)
    shot(f"{name}_routine")
    home()
    tap("دوري ودورك", exact=True)
    need("دورك أنت", 40)
    shot(f"{name}_turns")
    home()
    tap("المشاعر", exact=True)
    need("وين الوجه", 40)
    shot(f"{name}_emotions_easy")
    tap("أصعب", exact=True)
    time.sleep(2)
    shot(f"{name}_emotions_hard")
    home()
    tap("التركيز", exact=True)
    tap("5 دقايق", exact=True)
    time.sleep(3)
    shot(f"{name}_focus")


@step("تابلت بالطول")
def tablet_portrait():
    sized("tab_portrait", 800, 1280, 160)


@step("شاشة تلفون بالطول")
def phone_portrait():
    sized("phone", 1080, 2340, 440)


@step("تابلت 8 بوصة بالعرض")
def tablet8_landscape():
    sized("tab8_land", 1340, 800, 213)


shell("wm size reset")
shell("wm density reset")

# ---------- السجل ----------
log = adb("logcat", "-d", "-v", "time", timeout=120)
with open(f"{OUT}/logcat.txt", "w", encoding="utf-8") as f:
    f.write(log)
bad = [
    line for line in log.splitlines()
    if (("FATAL EXCEPTION" in line or "ANR in" in line or "Fatal signal" in line) or "E/flutter" in line)
]
ours = [line for line in log.splitlines() if re.search(r"/(flutter|TTS|FlutterTts|MediaPlayer)", line, re.I)]
crashed = any(f"ANR in {PKG}" in line for line in bad) or bool(
    re.search(r"FATAL EXCEPTION[^\n]*\n[^\n]*Process: " + re.escape(PKG), log)
) or bool(re.search(r"Fatal signal[^\n]*" + re.escape(PKG[-15:]), log))
info = {
    "android": shell("getprop ro.build.version.release").strip(),
    "abi": shell("getprop ro.product.cpu.abilist").strip(),
    "tts_engines": shell("pm list packages | grep -iE 'tts|pico'").strip(),
    "steps": results,
    "crashed": crashed,
    "errors": bad[:60],
    "app_log": ours[:120],
}
with open(f"{OUT}/result.json", "w", encoding="utf-8") as f:
    json.dump(info, f, ensure_ascii=False, indent=1)
print(json.dumps(info, ensure_ascii=False, indent=1))

if crashed or not all(r["ok"] for r in results):
    sys.exit(1)
