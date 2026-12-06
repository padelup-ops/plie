"""Prepare a demo for every Sellbird prospect that can be emailed.

usage: python3 tools/batch_demos.py SELLBIRD_DB [--limit N]

For each prospect with a verified or risky address and no demo link yet,
reads the company's site with tools/prepare.py, writes its fact sheet and
demo page, and stores "Lien de sa démo : URL" in the prospect's notes so
Sellbird's writer puts the link in the email. A site that can't be read
(empty, JavaScript-only, too thin) marks the prospect "skipped".
"""
import argparse
import json
import sqlite3
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import prepare  # noqa: E402

BASE = "https://bulle-assistant.netlify.app/demo/"


def build(row):
    pid, company, domain, city = row
    url = f"https://{domain}"
    try:
        title, text = prepare.crawl(url)
        if len(text) < 300:
            return pid, None, "site vide ou en JavaScript"
        k = prepare.fact_sheet(url, title, text, company, city or "")
        if len(k["facts"]) < 200:
            return pid, None, "pas assez d'informations"
        site_id = prepare.slug(f"{k['name'] or company} {k['city'] or city or ''}")
        (prepare.ROOT / "public" / "k").mkdir(parents=True, exist_ok=True)
        (prepare.ROOT / "public" / "k" / f"{site_id}.json").write_text(
            json.dumps({"name": k["name"] or company, "city": k["city"], "contact": k["contact"],
                        "facts": k["facts"]}, ensure_ascii=False, indent=1), encoding="utf-8")
        prepare.write_demo(site_id, k)
        return pid, site_id, None
    except SystemExit as e:
        return pid, None, str(e)[:120]
    except Exception as e:  # noqa: BLE001
        return pid, None, f"{type(e).__name__}: {str(e)[:100]}"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("db")
    ap.add_argument("--limit", type=int, default=200)
    a = ap.parse_args()
    db = sqlite3.connect(a.db)
    rows = db.execute(
        """select p.id, c.name, c.domain, c.location from prospects p
           join companies c on c.id = p.company_id
           where p.email_status in ('verified', 'risky') and p.status = 'new'
             and coalesce(p.personalization_notes, '') not like '%Lien de sa démo%'
           limit ?""", (a.limit,)).fetchall()
    ok = skipped = 0
    with ThreadPoolExecutor(max_workers=4) as pool:
        for pid, site_id, why in pool.map(build, rows):
            if site_id:
                db.execute("update prospects set personalization_notes = ? where id = ?",
                           (f"Lien de sa démo : {BASE}{site_id}/", pid))
                ok += 1
            else:
                db.execute("update prospects set status = 'skipped' where id = ?", (pid,))
                skipped += 1
                print(f"écarté {pid}: {why}", flush=True)
            db.commit()
    print(f"DEMOS DONE: {ok} démos, {skipped} écartés", flush=True)


if __name__ == "__main__":
    main()
