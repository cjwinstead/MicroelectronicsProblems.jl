#!/usr/bin/env python3
"""Receives homework submissions from the course notebooks and stores them in SQLite.

    python3 receiver.py --db submissions.db --port 8080      run the receiver
    python3 receiver.py --db submissions.db --csv            print a score summary as CSV

It needs only Python's standard library. It listens on 127.0.0.1, without encryption, so put it
behind a web server that provides HTTPS (examples for Apache and nginx are in README.md), and give
the public https:// address to the notebooks as `server` in schedule.toml.

Scores are computed on the students' machines and nothing here proves who sent a message. Use the
records to spot problems and to help with grade entry, and treat the notebooks students hand in as
the record that counts.
"""
import argparse
import csv
import json
import re
import sqlite3
import sys
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

FIELDS = {  # name: (type, check)
    "anumber": (str, re.compile(r"A\d{8}").fullmatch),
    "term": (str, re.compile(r"[\w-]{1,16}").fullmatch),
    "homework": (str, re.compile(r"[\w-]{1,16}").fullmatch),
    "problem": (str, re.compile(r"\w{1,64}").fullmatch),
    "time": (str, re.compile(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ").fullmatch),
    "event": (str, re.compile(r"[0-9a-f]{24}").fullmatch),
    "number": (int, lambda x: 0 < x < 1000),
    "seed": (int, lambda x: 0 <= x < 2**31),
    "attempt": (int, lambda x: 0 < x < 100000),
    "parts": (int, lambda x: 0 < x < 1000),
    "parts_correct": (int, lambda x: 0 <= x < 1000),
    "correct": (bool, lambda x: True),
}
MAX_BYTES = 4096


def connect(path):
    db = sqlite3.connect(path, timeout=10)
    cols = ", ".join(f"{k} {'TEXT' if t is str else 'INTEGER'} NOT NULL" for k, (t, _) in FIELDS.items() if k != "event")
    db.execute(f"CREATE TABLE IF NOT EXISTS submissions (event TEXT PRIMARY KEY, {cols}, received TEXT NOT NULL)")
    return db


def validate(body):
    m = json.loads(body)
    if not isinstance(m, dict):
        raise ValueError("expected an object")
    for k, (t, ok) in FIELDS.items():
        if type(m.get(k)) is not t or not ok(m[k]):
            raise ValueError(f"bad or missing field: {k}")
    return {k: m[k] for k in FIELDS}


class Handler(BaseHTTPRequestHandler):
    db_path = None
    timeout = 10

    def reply(self, status, text):
        data = text.encode()
        self.send_response(status)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_POST(self):
        try:
            n = int(self.headers.get("Content-Length", 0))
        except ValueError:
            n = 0
        if not 0 < n <= MAX_BYTES:
            return self.reply(400, "bad length\n")
        try:
            m = validate(self.rfile.read(n))
        except (ValueError, UnicodeDecodeError) as e:
            return self.reply(422, f"{e}\n")
        m["received"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        db = connect(self.db_path)
        try:
            with db:  # a repeated event is the same submission sent twice: ignore it
                db.execute(f"INSERT OR IGNORE INTO submissions ({', '.join(m)}) VALUES ({', '.join('?' * len(m))})", list(m.values()))
        finally:
            db.close()
        self.reply(200, "ok\n")

    def do_GET(self):  # nothing about students is readable from the web
        self.reply(200, "homework receiver is running\n")

    def log_message(self, fmt, *args):  # no addresses in the log
        sys.stderr.write(f"{self.log_date_time_string()} {fmt % args}\n")


def summary(path):
    rows = connect(path).execute(
        """SELECT term, homework, anumber, COUNT(DISTINCT problem), SUM(best = parts), ROUND(SUM(1.0 * best / parts), 2), SUM(tries), MAX(last)
           FROM (SELECT term, homework, anumber, problem, MAX(parts) parts, MAX(parts_correct) best, MAX(attempt) tries, MAX(time) last
                 FROM submissions GROUP BY term, homework, anumber, problem)
           GROUP BY term, homework, anumber ORDER BY term, homework, anumber""")
    out = csv.writer(sys.stdout)
    out.writerow(["term", "homework", "anumber", "attempted", "solved", "points", "attempts", "last_submission_utc"])
    out.writerows(rows)


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--db", default="submissions.db")
    ap.add_argument("--port", type=int, default=8080)
    ap.add_argument("--csv", action="store_true", help="print a summary and exit")
    a = ap.parse_args()
    if a.csv:
        summary(a.db)
    else:
        connect(a.db).close()
        Handler.db_path = a.db
        print(f"listening on http://127.0.0.1:{a.port}", file=sys.stderr)
        ThreadingHTTPServer(("127.0.0.1", a.port), Handler).serve_forever()
