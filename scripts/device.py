"""Guarded installer for the two known ZecTrix layouts. Defaults to an offline audit."""
import argparse
from hashlib import md5, sha256
from io import BytesIO
import json
import os
from pathlib import Path
from types import SimpleNamespace
from esptool.cmds import write_flash
from backup import FLASH, connect, device, partitions, sha

ROOT = Path(__file__).resolve().parents[1]
SECTOR = 4096
TABLE = 0x8000
APP_SIZE = 0x360000
DATA_SIZE = 0x90000
SLOT = APP_SIZE + DATA_SIZE
MODELS = {"note4": (0x610000, "xiaozhi"), "note4c": (0x410000, "note4c_starter")}


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def app_name(binary):
    return binary[80:112].split(b"\0")[0].decode("ascii", errors="replace")


def known_table(offset):
    # Only two entries, followed by the IDF partition digest and erased padding.
    import struct
    rows = struct.pack("<HBBII16sI", 0x50AA, 0, 0, offset, APP_SIZE, b"tinta", 0)
    rows += struct.pack("<HBBII16sI", 0x50AA, 1, 2, offset+APP_SIZE, DATA_SIZE, b"nvs", 0)
    return (rows + b"\xeb\xeb" + b"\xff"*14 + md5(rows).digest()).ljust(SECTOR, b"\xff")


def factory_layout(original, model):
    rows = partitions(original)
    table = original[TABLE:TABLE + SECTOR]
    end = 32 * len(rows)
    marker = b"\xeb\xeb" + b"\xff" * 14 + md5(table[:end]).digest()
    require(rows and table[end:end + len(marker)] == marker,
            "No se pudo comprobar la tabla de particiones original.")
    regions = {row["label"]: row for row in rows}
    require(len(regions) == len(rows) and "ota_0" in regions and "ota_1" in regions,
            "Faltan bancos de aplicación o hay nombres de partición repetidos.")
    previous = TABLE + SECTOR
    for row in sorted(rows, key=lambda item: item["offset"]):
        require(row["offset"] >= previous and row["offset"] % SECTOR == 0 and row["size"] % SECTOR == 0,
                "Las particiones se superponen o no respetan el tamaño de sector.")
        previous = row["offset"] + row["size"]
    offset, stock = MODELS[model]
    first = regions["ota_0"]
    spare = regions["ota_1"]
    require(first["kind"] == spare["kind"] == 0 and first["flags"] == spare["flags"] == 0 and
            first.get("project") == stock and first["offset"] == 0x20000 and
            first["offset"] + first["size"] == offset and first["subtype"] == 16 and
            spare["offset"] == offset and spare["size"] >= SLOT and spare["subtype"] == 17 and
            original[offset:offset+SLOT] == b"\xff"*SLOT,
            "Diseño de memoria distinto o banco de reserva ocupado.")
    return offset, first


def plan(model, folder, restore=False):
    folder = folder / model
    meta = json.loads((folder / "manifest.json").read_text())
    original = (folder / "factory.bin").read_bytes()
    require(meta["model"] == model and len(original) == FLASH and sha(original) == meta["sha256"],
            "El respaldo o el modelo no coincide con el manifiesto.")
    require((folder / "read2.bin").read_bytes() == original, "Las copias de origen difieren.")
    offset, first = factory_layout(original, model)
    table = known_table(offset)
    app = None
    if not restore:
        build = ROOT / "build" / model
        generated = (build / "partition_table" / "partition-table.bin").read_bytes()
        require(generated.ljust(SECTOR,b"\xff") == table, "Tabla incompatible con el banco de reserva.")
        app = (build / f"tinta_{model}.bin").read_bytes()
        require(256 < len(app) <= APP_SIZE and app[0] == 0xe9 and app[12:14] == b"\x09\x00" and
                app[23] == 1 and app_name(app) == f"tinta_{model}" and
                app[-32:] == sha256(app[:-32]).digest(), "El binario no corresponde al modelo o está incompleto.")
    return SimpleNamespace(model=model, usb=meta["usb"], original=original, offset=offset,
                           factory=original[TABLE:TABLE+SECTOR], table=table, app=app, first=first)


def write_checked(esp, address, data, name):
    print(f"{name} · {len(data)} bytes en {address:#x}", flush=True)
    f = BytesIO(data)
    f.name = name
    args = SimpleNamespace(addr_filename=[(address,f)], force=False, compress=True, no_compress=False,
                           no_stub=False, erase_all=False, encrypt=False, encrypt_files=None,
                           ignore_flash_encryption_efuse_setting=False, flash_size="keep",
                           flash_mode="keep", flash_freq="keep")
    write_flash(esp,args)
    require(esp.read_flash(address,len(data)) == data, f"Falló la verificación de {name}.")
    print("Lectura verificada", sha(data)[:16], flush=True)


def deploy(p, port, action):
    require(action in ("check", "install", "restore"), "Acción desconocida.")
    require(device(port) == p.usb, "Este USB no corresponde al equipo respaldado.")
    esp = connect(port,p.usb)
    try:
        current = esp.read_flash(TABLE,SECTOR)
        boot = esp.read_flash(0,TABLE)
        require(boot == p.original[:TABLE], "Cambió el cargador de arranque.")
        off, size = p.first["offset"], p.first["size"]
        require(esp.flash_md5sum(off,size) == md5(p.original[off:off+size]).hexdigest(),
                "La aplicación original ya no coincide con el respaldo.")
        print(p.model, "identidad, arranque y aplicación de fábrica comprobados.", flush=True)
        if action == "restore":
            if current == p.factory:
                print("Ya está seleccionada la aplicación del fabricante.")
                return
            require(current in (p.table,b"\xff"*SECTOR), "La tabla no pertenece a esta instalación.")
            write_checked(esp,TABLE,p.factory,"tabla-original")
            print("Seleccionado firmware original. El banco de reserva se conserva.")
            return
        require(current in (p.factory,p.table), "Cambió la tabla. No se sobrescribirá.")
        head = esp.read_flash(p.offset,SECTOR)
        if current == p.factory and head == b"\xff"*SECTOR:
            require(esp.flash_md5sum(p.offset,SLOT) == md5(b"\xff"*SLOT).hexdigest(),
                    "El banco de reserva dejó de estar vacío.")
        else:
            require(app_name(head) == "tinta_"+p.model, "Banco de reserva ocupado por otro firmware.")
        if action == "check":
            print("Equipo compatible, sin escrituras.")
            return
        if esp.flash_md5sum(p.offset,len(p.app)) != md5(p.app).hexdigest():
            write_checked(esp,p.offset,p.app,"tinta_"+p.model)
        else:
            require(esp.read_flash(p.offset,len(p.app)) == p.app, "La aplicación instalada difiere.")
            print("La misma aplicación ya está instalada.")
        if current == p.factory:
            try:
                write_checked(esp,TABLE,p.table,"tabla-tinta")
            except Exception:
                print("No se verificó la tabla. Se repone la original.")
                write_checked(esp,TABLE,p.factory,"tabla-original")
                raise
        require(esp.read_flash(0,TABLE) == boot, "El arranque cambió de forma inesperada.")
        print("Tinta verificado, cargador original intacto.", flush=True)
    finally:
        esp.hard_reset()
        esp._port.close()


if __name__ == "__main__":
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model", choices=MODELS)
    parser.add_argument("backup", type=Path)
    parser.add_argument("--port")
    parser.add_argument("--action", choices=["audit","check","install","restore"], default="audit")
    args = parser.parse_args()
    p = plan(args.model,args.backup,args.action=="restore")
    print(f"{p.model} · banco {p.offset:#x} · copias idénticas · tabla válida", flush=True)
    if args.action != "audit":
        require(args.port, "Falta --port.")
        deploy(p,args.port,args.action)
