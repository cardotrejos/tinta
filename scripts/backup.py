"""Read-only backup of USB ESP32-S3 boards, using esptool 4.14."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import struct
from esptool.cmds import detect_flash_size
from esptool.targets.esp32s3 import ESP32S3ROM
from serial.tools.list_ports import comports

FLASH = 16 * 1024 * 1024


def device(port):
    matches = [p for p in comports() if p.device == port and (p.vid, p.pid) == (0x303A, 0x1001)]
    if len(matches) != 1 or not matches[0].serial_number:
        raise RuntimeError("Se requiere un ESP32-S3 con número de serie USB")
    return matches[0].serial_number.lower().replace(":", "")


def partitions(image):
    def field(raw):
        return raw.split(b"\0", 1)[0].decode("ascii", errors="replace")
    rows = []
    for off in range(0x8000, 0x8c00, 32):
        magic, kind, subtype, start, size, label, flags = struct.unpack_from("<HBBII16sI", image, off)
        if magic != 0x50AA:
            break
        if start + size > FLASH or not size:
            raise RuntimeError("Tabla de particiones inesperada")
        part = dict(label=field(label), kind=kind, subtype=subtype, offset=start, size=size, flags=flags)
        if kind == 0 and image[start+32:start+36] == bytes.fromhex("3254cdab"):
            part["version"] = field(image[start+48:start+80])
            part["project"] = field(image[start+80:start+112])
        rows.append(part)
    return rows


def sha(data):
    return hashlib.sha256(data).hexdigest()


def connect(port, expected):
    if device(port) != expected:
        raise RuntimeError("Se desconectó o cambió la unidad USB")
    esp = ESP32S3ROM(port)
    try:
        esp.connect(attempts=3)
        if bytes(esp.read_mac()).hex() != expected or esp.get_secure_boot_enabled() or esp.get_flash_encryption_enabled():
            raise RuntimeError("Identidad o protección incompatible. No se modificó la memoria.")
        esp = esp.run_stub()
        if detect_flash_size(esp) != "16MB":
            raise RuntimeError("Se esperaba una memoria de 16 MB")
        esp.change_baud(921600)
        esp.flash_set_parameters(FLASH)
        return esp
    except BaseException:
        esp.hard_reset()
        esp._port.close()
        raise


def backup(model, port, dest):
    os.umask(0o077)
    dest.mkdir(parents=True, exist_ok=True, mode=0o700)
    identity = device(port)
    folder = dest / model
    folder.mkdir(mode=0o700, exist_ok=True)
    if (folder / "factory.bin").exists():
        raise RuntimeError("Ya existe un respaldo para este nombre. Se conserva la copia anterior.")
    esp = connect(port, identity)
    try:
        for index in [1, 2]:
            print(model, "lectura", index, flush=True)
            image = esp.read_flash(0, FLASH, lambda n, total: print(model, f"{n >> 20} MiB", flush=True) if n % (4 << 20) == 0 else None)
            if len(image) != FLASH or not partitions(image):
                raise RuntimeError("Lectura o tabla de particiones incompleta")
            with (folder / f"read{index}.bin").open("xb") as f:
                f.write(image)
                f.flush()
                os.fsync(f.fileno())
    finally:
        esp.hard_reset()
        esp._port.close()
    first = (folder / "read1.bin").read_bytes()
    if first != (folder / "read2.bin").read_bytes():
        raise RuntimeError("Las dos lecturas no coinciden. Revisa el cable antes de continuar.")
    meta = dict(model=model, usb=identity, bytes=FLASH, sha256=sha(first), partitions=partitions(first))
    (folder / "read1.bin").rename(folder / "factory.bin")
    (folder / "manifest.json").write_text(json.dumps(meta, indent=2) + "\n")
    print(model, "2 copias verificadas", meta["sha256"][:12], flush=True)
    for part in meta["partitions"]:
        print(part["label"], hex(part["offset"]), hex(part["size"]), part.get("project", ""), part.get("version", ""))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model", choices=["note4", "note4c"])
    parser.add_argument("port")
    parser.add_argument("dest", type=Path)
    args = parser.parse_args()
    backup(args.model, args.port, args.dest)
