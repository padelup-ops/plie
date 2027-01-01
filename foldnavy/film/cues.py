"""Rejoue la partie du film sans la dessiner et note ce qui sonne, et quand.

    python film/cues.py <page du film/index.html> <cues.json>

La liste vient du jeu lui-même : chaque bruit que l'app aurait fait (tir, explosion, plouf…) avec son instant.
sound.py pose la bande-son dessus.
"""
import json
import pathlib
import sys

from playwright.sync_api import sync_playwright

page_file, dest = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2])
root = page_file.parent


def serve(route):
    path = (root / route.request.url.split("?")[0].split("/", 3)[3]).resolve()
    if path.is_file() and path.is_relative_to(root):
        route.fulfill(path=path)
    else:
        route.abort()


with sync_playwright() as pw:
    browser = pw.chromium.launch(headless=True, args=["--mute-audio", "--disable-gpu"])
    ctx = browser.new_context(offline=True)
    ctx.route("**/*", serve)
    page = ctx.new_page()
    page.goto(f"https://cinetic.invalid/{page_file.name}?cinetic=render", wait_until="load", timeout=60000)
    page.evaluate("() => window.cinetic.ready")
    cues = page.evaluate("() => window.filmCues()")
    browser.close()
dest.parent.mkdir(parents=True, exist_ok=True)
dest.write_text(json.dumps(cues) + "\n")
print(len(cues), "sons :", ", ".join(f"{t:.2f} {name}" for t, name in cues))
