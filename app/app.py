"""
Päkapiku Post – jõulusoovide veebirakendus (RS 10.0 lõpuprojekt).

* Kirjutused (INSERT/UPDATE) -> PostgreSQL Primary
* Lugemised (SELECT)         -> PostgreSQL Replica (kui kättesaamatu, siis Primary)
* /metrics  -> Prometheus,  logid JSON-ina stdout'i -> Promtail -> Loki
"""
import json
import logging
import os
import socket
import sys
import time

from flask import Flask, Response, abort, g, jsonify, redirect, render_template, request, url_for
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Gauge, Histogram, generate_latest
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

# ------------------------------------------------------------------ seadistus
NODE_NAME = os.getenv("NODE_NAME", socket.gethostname())
NODE_COLOR = os.getenv("NODE_COLOR", "#43a047")
HOSTNAME = socket.gethostname()

CATEGORIES = ["mänguasjad", "raamatud", "riided", "sport", "elamused", "muu"]
STATUSES = ["uus", "töös", "valmis"]


def _conninfo(host: str) -> str:
    return (
        f"host={host} port={os.getenv('DB_PORT', '5432')} dbname={os.getenv('DB_NAME', 'pakapikupost')} "
        f"user={os.getenv('DB_USER', 'pakapikk')} password={os.getenv('DB_PASSWORD', '')} "
        f"connect_timeout=2 application_name={HOSTNAME}"
    )


PRIMARY_HOST = os.getenv("DB_HOST", "db-primary")
READ_HOST = os.getenv("DB_READ_HOST", PRIMARY_HOST)

write_pool = ConnectionPool(_conninfo(PRIMARY_HOST), min_size=1, max_size=10, timeout=5, open=False)
write_pool.open(wait=False)
read_pool = None
if READ_HOST and READ_HOST != PRIMARY_HOST:
    read_pool = ConnectionPool(_conninfo(READ_HOST), min_size=1, max_size=10, timeout=2, open=False)
    read_pool.open(wait=False)

# ------------------------------------------------------------------ logimine (JSON)
class JsonFormatter(logging.Formatter):
    def format(self, record):
        data = {
            "time": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
            "level": record.levelname,
            "node": NODE_NAME,
            "msg": record.getMessage(),
        }
        data.update(getattr(record, "extra", {}))
        if record.exc_info:
            data["exception"] = self.formatException(record.exc_info)
        return json.dumps(data, ensure_ascii=False)


handler = logging.StreamHandler(sys.stdout)
handler.setFormatter(JsonFormatter())
log = logging.getLogger("pakapikupost")
log.setLevel(logging.INFO)
log.addHandler(handler)
log.propagate = False

# ------------------------------------------------------------------ mõõdikud
REQUESTS = Counter("app_http_requests_total", "HTTP päringud", ["node", "method", "endpoint", "status"])
LATENCY = Histogram("app_http_request_duration_seconds", "Päringu kestus", ["node", "endpoint"],
                    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5))
WISHES_CREATED = Counter("app_wishes_created_total", "Loodud soovid", ["node"])
DB_ERRORS = Counter("app_db_errors_total", "Andmebaasi vead", ["node", "target"])
READ_FALLBACK = Counter("app_db_read_fallback_total", "Lugemine suunati replikast primaarile", ["node"])
APP_INFO = Gauge("app_info", "Rakenduse info", ["node", "hostname"])
APP_INFO.labels(NODE_NAME, HOSTNAME).set(1)

app = Flask(__name__)


# ------------------------------------------------------------------ DB abifunktsioonid
def db_read(sql, params=None, prefer_primary=False):
    """SELECT replikast; kui replika pole kättesaadav -> primaarist."""
    if read_pool is not None and not prefer_primary:
        try:
            with read_pool.connection() as conn, conn.cursor(row_factory=dict_row) as cur:
                cur.execute(sql, params)
                g.read_source = "replika"
                return cur.fetchall()
        except Exception as exc:  # noqa: BLE001
            DB_ERRORS.labels(NODE_NAME, "replica").inc()
            READ_FALLBACK.labels(NODE_NAME).inc()
            log.warning("Replika pole kättesaadav, loen primaarist", extra={"extra": {"error": str(exc)[:200]}})
    with write_pool.connection() as conn, conn.cursor(row_factory=dict_row) as cur:
        cur.execute(sql, params)
        g.read_source = "primaar"
        return cur.fetchall()


def db_write(sql, params=None):
    with write_pool.connection() as conn, conn.cursor(row_factory=dict_row) as cur:
        cur.execute(sql, params)
        row = cur.fetchone() if cur.description else None
        conn.commit()
        return row


# ------------------------------------------------------------------ päringu elutsükkel
@app.before_request
def _start_timer():
    g.start = time.perf_counter()
    g.read_source = "-"


@app.after_request
def _after(resp):
    endpoint = request.url_rule.rule if request.url_rule else "404"
    duration = time.perf_counter() - g.get("start", time.perf_counter())
    if endpoint not in ("/metrics", "/health"):
        REQUESTS.labels(NODE_NAME, request.method, endpoint, str(resp.status_code)).inc()
        LATENCY.labels(NODE_NAME, endpoint).observe(duration)
        level = logging.ERROR if resp.status_code >= 500 else logging.INFO
        log.log(level, f"{request.method} {request.path} {resp.status_code}", extra={"extra": {
            "method": request.method, "path": request.path, "status": resp.status_code,
            "duration_ms": round(duration * 1000, 1), "client": request.headers.get("X-Real-IP", request.remote_addr),
            "db_read": g.get("read_source", "-"),
        }})
    resp.headers["X-App-Node"] = NODE_NAME
    return resp


@app.errorhandler(Exception)
def _on_error(exc):
    if hasattr(exc, "code") and isinstance(getattr(exc, "code"), int) and exc.code < 500:
        return exc
    log.exception("Käsitlemata viga")
    return render_template("error.html", node=NODE_NAME, color=NODE_COLOR, hostname=HOSTNAME, message=str(exc)[:300]), 500


# ------------------------------------------------------------------ lehed
@app.get("/")
def index():
    status_filter = request.args.get("status")
    fresh = request.args.get("fresh") == "1"  # pärast kirjutamist loe primaarist (replika viivitus)
    where, params = "", []
    if status_filter in STATUSES:
        where, params = "WHERE status = %s", [status_filter]
    wishes = db_read(f"SELECT * FROM wishes {where} ORDER BY created_at DESC LIMIT 100", params, prefer_primary=fresh)
    stats_rows = db_read("SELECT status, count(*) AS n FROM wishes GROUP BY status", prefer_primary=fresh)
    stats = {s: 0 for s in STATUSES}
    stats.update({r["status"]: r["n"] for r in stats_rows})
    return render_template(
        "index.html", wishes=wishes, stats=stats, total=sum(stats.values()),
        categories=CATEGORIES, statuses=STATUSES, status_filter=status_filter,
        node=NODE_NAME, color=NODE_COLOR, hostname=HOSTNAME, read_source=g.read_source,
        error=request.args.get("error"), ok=request.args.get("ok"),
    )


@app.post("/wishes")
def create_wish():
    name = (request.form.get("child_name") or "").strip()
    city = (request.form.get("city") or "").strip()
    wish = (request.form.get("wish") or "").strip()
    category = request.form.get("category") or "muu"
    if not name or not wish or len(name) > 80 or len(city) > 80 or len(wish) > 500 or category not in CATEGORIES:
        return redirect(url_for("index", error="Kontrolli välju: nimi ja soov on kohustuslikud."))
    row = db_write(
        "INSERT INTO wishes (child_name, city, wish, category, served_by) VALUES (%s,%s,%s,%s,%s) RETURNING id",
        (name, city or None, wish, category, NODE_NAME),
    )
    WISHES_CREATED.labels(NODE_NAME).inc()
    log.info("Uus soov salvestatud", extra={"extra": {"wish_id": row["id"], "category": category}})
    return redirect(url_for("index", ok=f"Soov #{row['id']} salvestatud ({NODE_NAME})", fresh=1))


@app.post("/wishes/<int:wish_id>/status")
def update_status(wish_id):
    status = request.form.get("status")
    if status not in STATUSES:
        abort(400)
    row = db_write(
        "UPDATE wishes SET status=%s, served_by=%s, updated_at=now() WHERE id=%s RETURNING id",
        (status, NODE_NAME, wish_id),
    )
    if row is None:
        abort(404)
    return redirect(url_for("index", ok=f"Soov #{wish_id} → {status}", fresh=1))


# ------------------------------------------------------------------ API ja tehnilised otspunktid
@app.get("/api/wishes")
def api_wishes():
    rows = db_read("SELECT * FROM wishes ORDER BY created_at DESC LIMIT 100")
    for r in rows:
        r["created_at"] = r["created_at"].isoformat()
        r["updated_at"] = r["updated_at"].isoformat()
    return jsonify(node=NODE_NAME, read_source=g.read_source, count=len(rows), wishes=rows)


@app.get("/api/info")
def api_info():
    return jsonify(node=NODE_NAME, hostname=HOSTNAME, primary=PRIMARY_HOST, read_host=READ_HOST)


@app.get("/health")
def health():
    try:
        with write_pool.connection(timeout=2) as conn:
            conn.execute("SELECT 1")
        return jsonify(status="ok", node=NODE_NAME), 200
    except Exception as exc:  # noqa: BLE001
        return jsonify(status="db_unavailable", node=NODE_NAME, error=str(exc)[:200]), 503


@app.get("/demo/error")
def demo_error():
    """Demo jaoks: tekitab teadlikult 500 vea, et näidata seda Grafanas/Lokis."""
    raise RuntimeError("Demo viga: päkapikk komistas kingikoti otsa!")


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


log.info("Rakendus käivitus", extra={"extra": {"hostname": HOSTNAME, "primary": PRIMARY_HOST, "read_host": READ_HOST}})
