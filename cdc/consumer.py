"""Change data capture: reads the Postgres logical replication stream (test_decoding plugin)
and writes one audit_log row per change to the task table. No Debezium, no polling."""
import json
import os
import re
import time

import psycopg2
import psycopg2.errors
import psycopg2.extras

import jsonlog

logger = jsonlog.setup("cdc")
SLOT = os.environ.get("CDC_SLOT", "tao_audit")
WATCHED = {"public.task"}
CHANGE = re.compile(r"^table (\S+): (INSERT|UPDATE|DELETE): (.*)$")
COLUMN = re.compile(r"(\w+)\[([^\]]+)\]:('(?:[^']|'')*'|\S+)")


def dsn() -> str:
    e = os.environ.get
    return (f"host={e('POSTGRES_HOST', 'postgres')} port={e('POSTGRES_PORT', '5432')} dbname={e('POSTGRES_DB', 'agentops')} "
            f"user={e('POSTGRES_USER', 'agentops')} password={e('POSTGRES_PASSWORD', '')} sslmode={e('POSTGRES_SSLMODE', 'prefer')}")


def parse(line: str):
    """'table public.task: UPDATE: id[bigint]:1 status[character varying]:'done'' -> (table, op, row)."""
    m = CHANGE.match(line)
    if not m:
        return None
    row = {}
    for name, typ, raw in COLUMN.findall(m.group(3)):
        if raw.startswith("'"):
            value = raw[1:-1].replace("''", "'")
            if typ in ("json", "jsonb"):
                value = json.loads(value)
        elif raw == "null":
            value = None
        elif typ in ("bigint", "integer", "smallint"):
            value = int(raw)
        else:
            value = raw
        row[name] = value
    return m.group(1), m.group(2), row


class Writer:
    def __init__(self):
        self.conn = psycopg2.connect(dsn())
        self.conn.autocommit = True

    def __call__(self, msg):
        parsed = parse(msg.payload)
        if parsed and parsed[0] in WATCHED:
            table, op, row = parsed
            with self.conn.cursor() as cur:
                cur.execute('insert into audit_log ("table", op, "row", lsn, at) values (%s, %s, %s, %s, now())',
                            (table.split(".")[-1], op, json.dumps(row), str(msg.data_start)))
            jsonlog.log(logger, "audit row written", table=table, op=op, id=row.get("id"), status=row.get("status"))
        msg.cursor.send_feedback(flush_lsn=msg.data_start)


def grant_replication():
    """Managed Postgres (Azure Flexible Server) admins lack REPLICATION until they grant it to themselves."""
    conn = psycopg2.connect(dsn())
    conn.autocommit = True
    try:
        with conn.cursor() as cur:
            cur.execute("select rolreplication or rolsuper from pg_roles where rolname = current_user")
            if not cur.fetchone()[0]:
                cur.execute("alter role current_user with replication")
                jsonlog.log(logger, "replication attribute granted to current user")
    finally:
        conn.close()


def run():
    grant_replication()
    conn = psycopg2.connect(dsn(), connection_factory=psycopg2.extras.LogicalReplicationConnection)
    cur = conn.cursor()
    try:
        cur.create_replication_slot(SLOT, output_plugin="test_decoding")
        jsonlog.log(logger, "replication slot created", slot=SLOT)
    except psycopg2.errors.DuplicateObject:
        jsonlog.log(logger, "replication slot exists", slot=SLOT)
    cur.start_replication(slot_name=SLOT, decode=True, options={"skip-empty-xacts": "1", "include-xids": "0"})
    jsonlog.log(logger, "streaming changes", slot=SLOT, watched=sorted(WATCHED))
    cur.consume_stream(Writer())


if __name__ == "__main__":
    while True:  # the audit table may not exist until migrations ran; retry instead of crashing
        try:
            run()
        except Exception as exc:  # noqa: BLE001
            jsonlog.log(logger, "cdc consumer error, retrying", error=str(exc))
            time.sleep(5)
