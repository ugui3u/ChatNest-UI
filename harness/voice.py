"""Single-user, memory-only PCM relay. Bind to loopback behind the same TLS proxy as ChatNest."""
import asyncio
import base64
import hmac
import json
import logging
import os

from websockets.asyncio.client import connect
from websockets.asyncio.server import serve

TOKEN = os.environ["CHATNEST_TOKEN"].encode()
ORIGIN = os.environ["CHATNEST_ORIGIN"]
if len(TOKEN) < 24 or not ORIGIN.startswith("https://"):
    raise ValueError("Private HTTPS configuration required")

slots = asyncio.Semaphore(3)
MODEL = "gpt-live-transcribe"
CONFIG = {"type": "session.update", "session": {"type": "transcription", "audio": {"input": {
    "format": {"type": "audio/pcm", "rate": 24000},
    "transcription": {"model": MODEL}, "turn_detection": None,
}}}}


def api_key():
    if os.getenv("CHATNEST_USE_KEYPOOL") == "1":
        from kelivo_openai import OpenAIAuth
        pool = OpenAIAuth()
        return pool.keys[pool.choose([])]
    return os.environ["OPENAI_API_KEY"]


async def transcribe(client, upstream):
    complete = asyncio.Event()
    committed = None
    pending = {}
    sending = False

    async def audio():
        nonlocal sending
        size = 0
        while True:
            frame = await client.recv()
            if frame == "commit" and size >= 4800 and not sending:
                sending = True
                await upstream.send('{"type":"input_audio_buffer.commit"}')
            elif not sending and isinstance(frame, bytes) and frame and len(frame) % 2 == 0:
                size += len(frame)
                if size > 57 * 48000:
                    raise ValueError()
                await upstream.send(json.dumps({"type": "input_audio_buffer.append",
                                                "audio": base64.b64encode(frame).decode()}))
            else:
                raise ValueError()

    async def events():
        nonlocal committed
        while True:
            event = json.loads(await upstream.recv())
            kind = event["type"]
            if kind == "input_audio_buffer.committed" and sending:
                committed = event["item_id"]
            elif kind == "conversation.item.input_audio_transcription.delta":
                await client.send(json.dumps({"partial": event["delta"]}))
            elif kind == "conversation.item.input_audio_transcription.completed":
                pending[event["item_id"]] = event["transcript"]
            elif kind == "error" or kind.endswith(".failed"):
                raise ValueError()
            if committed and committed in pending:
                await client.send(json.dumps({"final": pending[committed]}))
                complete.set()
                return

    async with asyncio.TaskGroup() as group:
        reader = group.create_task(audio())
        group.create_task(events())
        await complete.wait()
        reader.cancel()


async def handle(client):
    try:
        async with asyncio.timeout(6):
            first = await client.recv()
            if not isinstance(first, str) or not hmac.compare_digest(first.encode(), TOKEN):
                await client.close(1008)
                return
        if slots.locked():
            await client.close(1013)
            return
        async with slots, asyncio.timeout(78):
            async with connect("wss://api.openai.com/v1/realtime?intent=transcription",
                               additional_headers={"Authorization": "Bearer " + api_key()},
                               proxy=None, open_timeout=8, close_timeout=2) as upstream:
                async with asyncio.timeout(8):
                    if json.loads(await upstream.recv())["type"] != "session.created":
                        raise ValueError()
                    await upstream.send(json.dumps(CONFIG))
                    if json.loads(await upstream.recv())["type"] != "session.updated":
                        raise ValueError()
                await transcribe(client, upstream)
    except Exception:
        await client.close(1011)


async def main():
    logging.getLogger("websockets").setLevel(logging.CRITICAL)
    async with serve(handle, "127.0.0.1", 18789, origins=[None, ORIGIN],
                     max_size=65536, max_queue=16, compression=None, close_timeout=2) as server:
        await server.serve_forever()


if __name__ == "__main__":
    asyncio.run(main())
