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
            "Could not verify the original partition table.")
    regions = {row["label"]: row for row in rows}
    require(len(regions) == len(rows) and "ota_0" in regions and "ota_1" in regions,
            "Missing app slots or duplicate partition names.")
    previous = TABLE + SECTOR
    for row in sorted(rows, key=lambda item: item["offset"]):
        require(row["offset"] >= previous and row["offset"] % SECTOR == 0 and row["size"] % SECTOR == 0,
                "Overlapping partitions or invalid sector alignment.")
        previous = row["offset"] + row["size"]
    offset, stock = MODELS[model]
    first = regions["ota_0"]
    spare = regions["ota_1"]
    require(first["kind"] == spare["kind"] == 0 and first["flags"] == spare["flags"] == 0 and
            first.get("project") == stock and first["offset"] == 0x20000 and
            first["offset"] + first["size"] == offset and first["subtype"] == 16 and
            spare["offset"] == offset and spare["size"] >= SLOT and spare["subtype"] == 17 and
            original[offset:offset+SLOT] == b"\xff"*SLOT,
            "Unsupported flash layout or occupied spare slot.")
    return offset, first


def plan(model, folder, restore=False):
    folder = folder / model
    meta = json.loads((folder / "manifest.json").read_text())
    original = (folder / "factory.bin").read_bytes()
    require(meta["model"] == model and len(original) == FLASH and sha(original) == meta["sha256"],
            "The backup or the model does not match the manifest.")
    require((folder / "read2.bin").read_bytes() == original, "The two factory copies differ.")
    offset, first = factory_layout(original, model)
    table = known_table(offset)
    app = None
    if not restore:
        build = ROOT / "build" / model
        generated = (build / "partition_table" / "partition-table.bin").read_bytes()
        require(generated.ljust(SECTOR,b"\xff") == table, "Partition table incompatible with the spare slot.")
        app = (build / f"tinta_{model}.bin").read_bytes()
        require(256 < len(app) <= APP_SIZE and app[0] == 0xe9 and app[12:14] == b"\x09\x00" and
                app[23] == 1 and app_name(app) == f"tinta_{model}" and
                app[-32:] == sha256(app[:-32]).digest(), "The firmware binary is incomplete or targets another model.")
    return SimpleNamespace(model=model, usb=meta["usb"], original=original, offset=offset,
                           factory=original[TABLE:TABLE+SECTOR], table=table, app=app, first=first)


def write_checked(esp, address, data, name):
    print(f"{name} · {len(data)} bytes at {address:#x}", flush=True)
    f = BytesIO(data)
    f.name = name
    args = SimpleNamespace(addr_filename=[(address,f)], force=False, compress=True, no_compress=False,
                           no_stub=False, erase_all=False, encrypt=False, encrypt_files=None,
                           ignore_flash_encryption_efuse_setting=False, flash_size="keep",
                           flash_mode="keep", flash_freq="keep")
    write_flash(esp,args)
    require(esp.read_flash(address,len(data)) == data, f"Readback verification failed for {name}.")
    print("Readback verified", sha(data)[:16], flush=True)


def deploy(p, port, action):
    require(action in ("check", "install", "restore"), "Unknown action.")
    require(device(port) == p.usb, "USB identity does not match the backup.")
    esp = connect(port,p.usb)
    try:
        current = esp.read_flash(TABLE,SECTOR)
        boot = esp.read_flash(0,TABLE)
        require(boot == p.original[:TABLE], "The bootloader has changed.")
        off, size = p.first["offset"], p.first["size"]
        require(esp.flash_md5sum(off,size) == md5(p.original[off:off+size]).hexdigest(),
                "The original application no longer matches the backup.")
        print(p.model, "identity, bootloader and factory app verified.", flush=True)
        if action == "restore":
            if current == p.factory:
                print("The factory application is already selected.")
                return
            require(current in (p.table,b"\xff"*SECTOR), "This partition table does not belong to this installation.")
            write_checked(esp,TABLE,p.factory,"original-table")
            print("Factory firmware selected. The spare slot is unchanged.")
            return
        require(current in (p.factory,p.table), "Partition table changed. Refusing to overwrite it.")
        head = esp.read_flash(p.offset,SECTOR)
        if current == p.factory and head == b"\xff"*SECTOR:
            require(esp.flash_md5sum(p.offset,SLOT) == md5(b"\xff"*SLOT).hexdigest(),
                    "The spare slot is no longer empty.")
        else:
            require(app_name(head) == "tinta_"+p.model, "Another firmware occupies the spare slot.")
        if action == "check":
            print("Compatible device. No writes performed.")
            return
        if esp.flash_md5sum(p.offset,len(p.app)) != md5(p.app).hexdigest():
            write_checked(esp,p.offset,p.app,"tinta_"+p.model)
        else:
            require(esp.read_flash(p.offset,len(p.app)) == p.app, "The installed application differs.")
            print("This application is already installed.")
        if current == p.factory:
            try:
                write_checked(esp,TABLE,p.table,"tinta-table")
            except Exception:
                print("Table verification failed. Restoring the original table.")
                write_checked(esp,TABLE,p.factory,"original-table")
                raise
        require(esp.read_flash(0,TABLE) == boot, "The bootloader changed unexpectedly.")
        print("Tinta verified. Original bootloader intact.", flush=True)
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
    print(f"{p.model} · slot {p.offset:#x} · identical copies · valid partition table", flush=True)
    if args.action != "audit":
        require(args.port, "Supply --port.")
        deploy(p,args.port,args.action)
