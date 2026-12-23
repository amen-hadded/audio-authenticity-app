import io

import numpy as np
import pytest
from scipy.io import wavfile

import app as server


@pytest.fixture
def client(tmp_path, monkeypatch):
    for name in ("UPLOAD_FOLDER", "WATERMARKED_FOLDER"):
        folder = tmp_path / name.lower()
        folder.mkdir()
        monkeypatch.setattr(server, name, str(folder))
    return server.app.test_client()


def tone(seconds=60, rate=44100):
    t = np.arange(rate * seconds) / rate
    buffer = io.BytesIO()
    wavfile.write(buffer, rate, (9000 * np.sin(2 * np.pi * 440 * t)).astype(np.int16))
    buffer.seek(0)
    return buffer


def upload(client, data, name="tone.wav"):
    reply = client.post("/upload", data={"audio": (data, name), "uid": "u" * 28})
    assert reply.status_code == 200
    return reply.json["filename"]


def test_watermark_download_and_extract(client):
    message = "A:Amen|D:250520"
    name = upload(client, tone())
    marked = client.post("/watermark", json={"filename": name, "watermark_text": message})
    assert marked.status_code == 200, marked.json

    url = f"/download/{marked.json['watermarked_folder']}/{marked.json['watermarked_file']}"
    file = client.get(url)
    assert file.status_code == 200

    received = upload(client, io.BytesIO(file.data))
    found = client.post("/extract_watermark", json={"filename": received})
    assert found.json["watermark"].strip() == message


@pytest.mark.parametrize("path", ["../app.py", "..\\app.py", "/etc/passwd"])
def test_paths_outside_the_storage_are_refused(client, path):
    for route in ("/analyze", "/watermark", "/extract_watermark"):
        assert client.post(route, json={"filename": path}).status_code == 404


def test_errors_do_not_leak_a_traceback(client):
    name = upload(client, io.BytesIO(b"not audio"))
    reply = client.post("/watermark", json={"filename": name})
    assert reply.status_code == 500
    assert "traceback" not in reply.json
