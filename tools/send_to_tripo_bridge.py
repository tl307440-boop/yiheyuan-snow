"""
Zero-dependency RFC 6455 WebSocket client to push a 3D model (GLB/FBX/OBJ/ZIP)
directly into the live Godot Editor's Tripo3d_Godot_Bridge plugin on ws://127.0.0.1:60650.
"""

import base64
import hashlib
import json
import os
import secrets
import socket
import struct
import sys
import uuid

HOST = "127.0.0.1"
PORT = 60650
CHUNK_SIZE = 4 * 1024 * 1024  # 4 MB (< 5 MB server chunk cap)


class SimpleWSClient:
    def __init__(self, host: str, port: int, timeout: float = 30.0) -> None:
        self.sock = socket.create_connection((host, port), timeout=timeout)
        self.sock.settimeout(timeout)
        self._buf = bytearray()
        self._handshake()

    def _handshake(self) -> None:
        key_bytes = secrets.token_bytes(16)
        sec_key = base64.b64encode(key_bytes).decode("ascii")
        req = (
            f"GET / HTTP/1.1\r\n"
            f"Host: {HOST}:{PORT}\r\n"
            f"Upgrade: websocket\r\n"
            f"Connection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {sec_key}\r\n"
            f"Sec-WebSocket-Version: 13\r\n\r\n"
        ).encode("ascii")
        self.sock.sendall(req)
        while b"\r\n\r\n" not in self._buf:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise RuntimeError("WebSocket handshake closed before response headers")
            self._buf.extend(chunk)
        idx = self._buf.index(b"\r\n\r\n") + 4
        hdr = self._buf[:idx].decode("latin1")
        del self._buf[:idx]
        if "101" not in hdr.splitlines()[0]:
            raise RuntimeError(f"WebSocket upgrade rejected: {hdr.splitlines()[0]}")
        expected = base64.b64encode(
            hashlib.sha1((sec_key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode("ascii")).digest()
        ).decode("ascii")
        if expected not in hdr:
            raise RuntimeError("Invalid Sec-WebSocket-Accept from server")

    def _recv_exact(self, n: int) -> bytes:
        while len(self._buf) < n:
            chunk = self.sock.recv(max(4096, n - len(self._buf)))
            if not chunk:
                raise EOFError("Socket closed while reading WebSocket frame")
            self._buf.extend(chunk)
        out = bytes(self._buf[:n])
        del self._buf[:n]
        return out

    def send_frame(self, opcode: int, payload: bytes) -> None:
        header = bytearray()
        header.append(0x80 | (opcode & 0x0F))
        length = len(payload)
        if length < 126:
            header.append(0x80 | length)
        elif length < 65536:
            header.append(0x80 | 126)
            header.extend(struct.pack("!H", length))
        else:
            header.append(0x80 | 127)
            header.extend(struct.pack("!Q", length))
        mask = secrets.token_bytes(4)
        header.extend(mask)
        masked = bytes(b ^ mask[i & 3] for i, b in enumerate(payload))
        self.sock.sendall(bytes(header) + masked)

    def send_json(self, obj: dict) -> None:
        self.send_frame(0x01, json.dumps(obj, separators=(",", ":")).encode("utf-8"))

    def send_binary(self, payload: bytes) -> None:
        self.send_frame(0x02, payload)

    def recv_frame(self) -> tuple[int, bytes]:
        while True:
            b1, b2 = struct.unpack("!BB", self._recv_exact(2))
            opcode = b1 & 0x0F
            masked = (b2 & 0x80) != 0
            length = b2 & 0x7F
            if length == 126:
                (length,) = struct.unpack("!H", self._recv_exact(2))
            elif length == 127:
                (length,) = struct.unpack("!Q", self._recv_exact(8))
            mask = self._recv_exact(4) if masked else b""
            data = self._recv_exact(length)
            if masked:
                data = bytes(b ^ mask[i & 3] for i, b in enumerate(data))
            if opcode == 0x09:  # Ping -> Pong
                self.send_frame(0x0A, data)
                continue
            return opcode, data

    def recv_json(self) -> dict:
        while True:
            op, data = self.recv_frame()
            if op == 0x08:
                raise EOFError("Server sent WebSocket close frame")
            if op in (0x01, 0x02):
                return json.loads(data.decode("utf-8"))

    def close(self) -> None:
        try:
            self.send_frame(0x08, b"")
        except OSError:
            pass
        self.sock.close()


def push_model(file_path: str, model_stem: str = "") -> None:
    if not os.path.isfile(file_path):
        raise FileNotFoundError(file_path)
    with open(file_path, "rb") as f:
        raw = f.read()

    ext = os.path.splitext(file_path)[1].lstrip(".").lower()
    stem = model_stem or os.path.splitext(os.path.basename(file_path))[0]
    file_id = str(uuid.uuid4())
    total_chunks = max(1, (len(raw) + CHUNK_SIZE - 1) // CHUNK_SIZE)

    ws = SimpleWSClient(HOST, PORT, timeout=45.0)
    try:
        # 1. Server emits handshake_ack upon OPEN
        ack = ws.recv_json()
        print("BRIDGE_HANDSHAKE_ACK:", ack)

        # 2. Send client handshake
        ws.send_json({"type": "handshake", "payload": {"clientName": "Tripo Studio"}})

        # 3. Stream binary chunks: UTF-8 JSON header + raw bytes
        for idx in range(total_chunks):
            chunk = raw[idx * CHUNK_SIZE : (idx + 1) * CHUNK_SIZE]
            header = {
                "type": "file_transfer",
                "payload": {
                    "fileId": file_id,
                    "fileName": stem,
                    "fileType": ext,
                    "chunkIndex": idx,
                    "chunkTotal": total_chunks,
                },
            }
            frame = json.dumps(header, separators=(",", ":")).encode("utf-8") + chunk
            ws.send_binary(frame)

            while True:
                msg = ws.recv_json()
                mtype = msg.get("type", "")
                if mtype == "file_transfer_ack":
                    print(f"CHUNK_ACK {idx + 1}/{total_chunks}:", msg.get("payload"))
                    if not msg.get("payload", {}).get("success", False):
                        raise RuntimeError(f"Chunk transfer rejected: {msg}")
                    break
                else:
                    print("BRIDGE_MSG:", msg)

        # 4. Wait for file_transfer_complete and import_complete
        while True:
            msg = ws.recv_json()
            mtype = msg.get("type", "")
            print("BRIDGE_EVENT:", msg)
            if mtype == "import_complete":
                payload = msg.get("payload", {})
                if not payload.get("success", False):
                    raise RuntimeError(f"Tripo Bridge import failed: {msg}")
                print("TRIPO_BRIDGE_IMPORT_SUCCESS:", payload.get("message", ""))
                break
    finally:
        ws.close()


if __name__ == "__main__":
    target = sys.argv[1]
    stem_arg = sys.argv[2] if len(sys.argv) > 2 else ""
    push_model(target, stem_arg)
