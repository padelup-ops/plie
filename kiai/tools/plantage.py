"""KIAI : résume un rapport de plantage du simulateur (.ips) : la cause, puis la pile du fil fautif.

Lancé par le workflow « Kiai - captures » quand l'autotest ne va pas au bout.
usage : plantage.py rapport.ips
"""
import json
import sys

text = open(sys.argv[1], encoding="utf-8", errors="replace").read()
head, _, body = text.partition("\n")
try:
    data = json.loads(body)
except ValueError:
    print(text[:8000])
    sys.exit(0)

try:
    print("appli :", json.loads(head).get("app_name"), json.loads(head).get("timestamp"))
except ValueError:
    pass
print("exception :", json.dumps(data.get("exception"), ensure_ascii=False))
print("fin :", json.dumps(data.get("termination"), ensure_ascii=False)[:600])
if data.get("asi"):
    print("message :", json.dumps(data["asi"], ensure_ascii=False)[:2500])
images = data.get("usedImages", [])


def show(frames):
    for frame in frames[:45]:
        index = frame.get("imageIndex", -1)
        image = images[index].get("name", "?") if 0 <= index < len(images) else "?"
        where = ""
        if frame.get("sourceFile"):
            where = " (%s:%s)" % (frame.get("sourceFile"), frame.get("sourceLine"))
        print("   %-28s %s%s" % (image, frame.get("symbol", "?"), where))


if data.get("lastExceptionBacktrace"):
    print("pile de l'exception :")
    show(data["lastExceptionBacktrace"])
for thread in data.get("threads", []):
    if thread.get("triggered"):
        print("fil fautif :", thread.get("queue", ""), thread.get("name", ""))
        show(thread.get("frames", []))
