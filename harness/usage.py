"""Summarize the gateway's recorded estimates. Never read messages or reprice history."""
import asyncio
import json
import os
import sqlite3
from contextlib import closing
from decimal import Decimal
from pathlib import Path


def charges(row, rates):
    """Explain a recorded estimate only if the current tariff reproduces it."""
    model = row["model"]
    tokens = row["input_tokens"]
    if model not in rates or tokens is None or row["output_tokens"] is None:
        return None
    base, read, output = (Decimal(str(v)) for v in rates[model])
    if model in ("gpt-5.6-sol", "gpt-6-luna") and tokens > 272000:
        base *= 2
        read *= 2
        output *= Decimal("1.5")
    cached = row["cached_tokens"] or 0
    writes = row["write_tokens"] or 0
    short = writes if row["assumed_30m"] else row["write_30m"] or 0
    long = row["write_12h"] or 0
    ordinary = tokens - cached - writes
    if ordinary < 0 or short + long != writes:
        return None
    parts = dict(ordinary=ordinary * base, read=cached * read,
                 write=base * (short * Decimal("1.25") + long * Decimal("2.5")),
                 output=row["output_tokens"] * output)
    if round(sum(parts.values()) / 1_000_000, 10) != Decimal(str(row["estimated_usd"])):
        return None
    return {k: value / 1_000_000 for k, value in parts.items()}


def snapshot(database, rates=None, details=False, receipt=None):
    # Quarter-hour buckets let the phone group by its own local day.
    groups = {}
    with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
        db.row_factory = sqlite3.Row
        fields = ("CAST(t.started AS INTEGER) AS start, c.rowid AS call_id, c.turn_id, c.stage"
                  if details else "CAST(t.started/900 AS INTEGER)*900 AS start")
        where = ""
        params = ()
        if receipt is not None:
            if not db.execute("SELECT 1 FROM sqlite_master WHERE name='usage_receipts'").fetchone():
                return []
            where = "WHERE c.turn_id IN (SELECT turn_id FROM usage_receipts WHERE receipt=?)"
            params = (receipt,)
        rows = db.execute(f"""
            SELECT {fields}, c.model, c.tier,
                   c.input_tokens, c.output_tokens, c.cached_tokens, c.write_tokens,
                   c.write_30m, c.write_12h, c.assumed_30m, c.estimated_usd
            FROM usage_calls c JOIN usage_turns t ON t.id=c.turn_id
            {where}
            ORDER BY 1, 2
        """, params)
        for row in rows:
            key = row["call_id"] if details else (row["start"], row["model"])
            if key not in groups:
                groups[key] = dict(start=row["start"], model=row["model"], calls=0, input=0, output=0,
                    incomplete=0, cached=0, measured=0,
                    cost=dict(usd=Decimal(0), subscription=0, unknown=0, unsplit=0,
                              ordinary=0, read=0, write=0, output=0, assumed=0))
            group = groups[key]
            group["calls"] += 1
            inp, out, cached = row["input_tokens"], row["output_tokens"], row["cached_tokens"]
            if details:
                group["call"] = dict(id=key, turn=row["turn_id"], stage=row["stage"],
                                     input=inp, output=out, cached=cached, write=row["write_tokens"])
            group["input"] += inp or 0
            group["output"] += out or 0
            group["incomplete"] += int(inp is None or out is None)
            if inp is not None and cached is not None and 0 <= cached <= inp:
                group["cached"] += cached
                group["measured"] += inp
            cost = group["cost"]
            if row["tier"] == "subscription":
                cost["subscription"] += 1
            elif row["estimated_usd"] is None:
                cost["unknown"] += 1
            else:
                cost["usd"] += Decimal(str(row["estimated_usd"]))
                cost["assumed"] += row["assumed_30m"] or 0
                parts = charges(row, rates or {})
                if parts is None:
                    cost["unsplit"] += 1
                else:
                    for k, amount in parts.items():
                        cost[k] += amount
    for group in groups.values():
        cost = group["cost"]
        for key in ("usd", "ordinary", "read", "write", "output"):
            cost[key] = float(cost[key])
    return list(groups.values())


async def main():
    database = Path(os.environ["USAGE_DATABASE"])
    rates = {}
    if os.environ.get("USAGE_GATEWAY_RATES") == "1":
        from kelivo_usage import RATES
        rates = RATES

    async def serve(reader, writer, details=False, single=False):
        try:
            receipt = (await reader.readline()).decode("ascii").strip() if single else None
            data = await asyncio.to_thread(snapshot, database, rates, details, receipt)
            writer.write(json.dumps(data, separators=(",", ":")).encode())
            await writer.drain()
        finally:
            writer.close()
            await writer.wait_closed()

    path = os.environ["CHATNEST_USAGE_SOCKET"]
    async with await asyncio.start_unix_server(serve, path=path) as summary, \
            await asyncio.start_unix_server(lambda r, w: serve(r, w, True), path=path + ".calls") as calls, \
            await asyncio.start_unix_server(lambda r, w: serve(r, w, True, True), path=path + ".reply") as reply:
        await asyncio.gather(summary.serve_forever(), calls.serve_forever(), reply.serve_forever())


if __name__ == "__main__":
    asyncio.run(main())
