import sqlite3
import tempfile
import unittest
from pathlib import Path
from usage import snapshot


class UsageTests(unittest.TestCase):
    def test_per_call_pricing_and_partial_coverage(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)/"ledger.sqlite"
            db = sqlite3.connect(path)
            db.executescript("""
                CREATE TABLE usage_turns(id, started);
                INSERT INTO usage_turns VALUES(1, 1000);
                CREATE TABLE usage_calls(turn_id, model, tier, input_tokens, output_tokens, cached_tokens,
                    write_tokens, write_30m, write_12h, assumed_30m, estimated_usd);
                INSERT INTO usage_calls VALUES
                  (1,'gpt-5.6-sol','default',1000,20,400,300,200,100,0,0.0048),
                  (1,'gpt-5.6-sol','default',300000,10,200000,100000,NULL,NULL,1,1.45045),
                  (1,'gpt-5.6-sol','subscription',500,15,50,NULL,NULL,NULL,0,0),
                  (1,'gpt-5.6-sol',NULL,NULL,NULL,NULL,NULL,NULL,NULL,0,NULL),
                  (1,'legacy',NULL,50,30,0,NULL,NULL,NULL,0,0.08);
            """)
            db.execute("ALTER TABLE usage_calls ADD COLUMN stage TEXT DEFAULT 'main'")
            db.commit()
            self.assertEqual(snapshot(path, details=True, receipt="none"), [])
            db.executescript("""
                CREATE TABLE usage_receipts(receipt,turn_id);
                INSERT INTO usage_turns VALUES(2,1000),(3,1000);
                INSERT INTO usage_calls(turn_id,model,input_tokens,stage) VALUES
                    (2,'legacy',17,'main'), (3,'legacy',22,'main');
                INSERT INTO usage_receipts VALUES('same',1), ('same',2), ('other',3);
            """)
            same = snapshot(path, details=True, receipt="same")
            self.assertEqual(len(same), 6)
            self.assertEqual({r["call"]["turn"] for r in same}, {1,2})
            self.assertEqual(snapshot(path, details=True, receipt="other")[0]["input"], 22)
            self.assertEqual(snapshot(path, details=True, receipt="missing"), [])
            db.executescript("DELETE FROM usage_calls WHERE turn_id > 1; DELETE FROM usage_turns WHERE id > 1;")
            db.close()
            calls = snapshot(path, {"gpt-5.6-sol": (5, 0.5, 30)}, details=True)
            self.assertEqual(len(calls), 5)
            self.assertEqual(len({row["call"]["id"] for row in calls}), 5)
            self.assertEqual(calls[0]["start"], 1000)
            self.assertEqual(calls[0]["call"], dict(id=1, turn=1, stage="main", input=1000,
                                                   output=20, cached=400, write=300))
            self.assertEqual(calls[0]["cost"]["read"], 0.0002)
            self.assertEqual(calls[0]["cost"]["write"], 0.0025)
            self.assertEqual(calls[2]["cost"]["subscription"], 1)
            self.assertIsNone(calls[3]["call"]["cached"])
            self.assertEqual(calls[4]["call"]["cached"], 0)
            row, legacy = snapshot(path, {"gpt-5.6-sol": (5, 0.5, 30)})
            self.assertEqual(row["cached"], 200450)
            self.assertEqual(row["cost"], dict(usd=1.45525, ordinary=0.0015, read=0.2002,
                write=1.2525, output=0.00105, subscription=1, unknown=1, assumed=1, unsplit=0))
            self.assertEqual(legacy["cost"]["unsplit"], 1)
            self.assertEqual(legacy["cost"]["usd"], 0.08)
            self.assertEqual(snapshot(path)[0]["cost"]["unsplit"], 2)
