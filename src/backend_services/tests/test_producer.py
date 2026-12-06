import asyncio

from api_transcoder.events.producer import KafkaProducer


def test_async_with_starts_and_stops_producer(monkeypatch):
    calls = []

    async def run():
        p = KafkaProducer(bootstrap_servers="localhost:9092", topic="t")
        monkeypatch.setattr(p.producer, "start", lambda: _record(calls, "start"))
        monkeypatch.setattr(p.producer, "stop", lambda: _record(calls, "stop"))
        async with p as entered:
            assert entered is p
        assert calls == ["start", "stop"]

    asyncio.run(run())


async def _record(calls, name):
    calls.append(name)
