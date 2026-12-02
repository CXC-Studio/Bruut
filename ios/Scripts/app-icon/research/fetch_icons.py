"""Fetch competitors' current App Store icons for a research sheet.

    python3 fetch_icons.py OUT_DIR

For each app: search the App Store website (US), take the first result
whose link matches the expected slug, read the page's og:image (the app's
icon artwork) and download that artwork at 512 px. Writes OUT_DIR/<key>.png
and OUT_DIR/found.json (name, App Store link, icon URL) plus a list of the
apps it could not find. Research only: nothing here ships.
"""
import json
import os
import re
import subprocess
import sys
import urllib.parse

APPS = [
    # key, display name, search term, slug hint
    ("hevy", "Hevy", "hevy workout tracker", "hevy-workout"),
    ("strong", "Strong", "strong workout tracker gym log", "strong-workout-tracker-gym-log"),
    ("fitbod", "Fitbod", "fitbod", "fitbod"),
    ("ladder", "Ladder", "ladder strength training", "ladder"),
    ("jefit", "Jefit", "jefit", "jefit"),
    ("alpha", "Alpha Progression", "alpha progression", "alpha-progression"),
    ("boostcamp", "Boostcamp", "boostcamp", "boostcamp"),
    ("stronglifts", "StrongLifts 5x5", "stronglifts", "stronglifts"),
    ("caliber", "Caliber", "caliber strength training", "caliber"),
    ("future", "Future", "future fitness coaching", "future"),
    ("drmuscle", "Dr. Muscle", "dr muscle", "dr-muscle"),
    ("macrofactor", "MacroFactor", "macrofactor", "macrofactor"),
    ("rp", "RP Hypertrophy", "rp hypertrophy", "rp-hypertrophy"),
    ("gymshark", "Gymshark Training", "gymshark training", "gymshark"),
    ("ntc", "Nike Training Club", "nike training club", "nike-training-club"),
    ("peloton", "Peloton", "peloton", "peloton"),
    ("strava", "Strava", "strava", "strava"),
    ("whoop", "WHOOP", "whoop", "whoop"),
    ("oura", "Oura", "oura", "oura"),
    ("gentler", "Gentler Streak", "gentler streak", "gentler-streak"),
    ("runna", "Runna", "runna", "runna"),
    ("bevel", "Bevel", "bevel health", "bevel"),
    ("tempo", "Tempo", "tempo fit", "tempo"),
    ("centr", "Centr", "centr", "centr"),
    ("sweat", "Sweat", "sweat kayla itsines", "sweat"),
    ("freeletics", "Freeletics", "freeletics", "freeletics"),
    ("fitness", "Apple Fitness", "apple fitness", "/fitness/"),
    ("liftoff", "Liftoff", "liftoff workout", "liftoff"),
    ("setgraph", "Setgraph", "setgraph", "setgraph"),
    ("gymbook", "GymBook", "gymbook", "gymbook"),
    ("evolve", "EvolveYou", "evolveyou", "evolve"),
    ("sbtd", "Stronger by the Day", "stronger by the day", "stronger-by-the-day"),
    ("gravl", "Gravl", "gravl", "gravl"),
    ("lyfta", "Lyfta", "lyfta", "lyfta"),
    ("athlytic", "Athlytic", "athlytic", "athlytic"),
    ("train", "Train Fitness", "train fitness ai gym", "train"),
    ("motion", "Motion (lifting)", "motion lifting workout", "motion"),
]


def get(url, out=None):
    args = ["curl", "-sS", "-L", "-m", "25", url]
    if out:
        args += ["-o", out]
        return subprocess.run(args, capture_output=True).returncode == 0
    return subprocess.run(args, capture_output=True, text=True).stdout


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    found, missing = {}, []
    for key, name, term, hint in APPS:
        html = get("https://apps.apple.com/us/iphone/search?term=" + urllib.parse.quote(term))
        links = list(dict.fromkeys(re.findall(r"/us/app/[a-z0-9-]*/id\d+", html)))
        if hint.startswith("/"):
            hits = [l for l in links if l.split("/")[3] == hint.strip("/")]
        else:
            hits = [l for l in links if hint in l]
        if not hits:
            missing.append((name, links[:3]))
            print("MISSING", name, links[:3])
            continue
        page = "https://apps.apple.com" + hits[0]
        html = get(page)
        m = re.search(r'<meta property="og:image" content="([^"]+)"', html)
        if not m:
            missing.append((name, [page]))
            print("NO IMAGE", name, page)
            continue
        base = m.group(1).rsplit("/", 1)[0]
        icon = base + "/512x512bb.png"
        if get(icon, os.path.join(out, key + ".png")):
            found[key] = dict(name=name, page=page, icon=icon)
            print("ok", name, hits[0])
        else:
            missing.append((name, [page]))
    with open(os.path.join(out, "found.json"), "w") as f:
        json.dump(dict(found=found, missing=missing), f, indent=1)


if __name__ == "__main__":
    main()
