#!/usr/bin/env python3
"""Compare the same C protocol tests linked against Apple and ESP32-S3 Blood."""
from pathlib import Path
import subprocess
from threading import Timer

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
DONE = "Header, profiles, 06:00 rollover, focus and digits OK"


def compare(expected, stream):
    """Ignore boot messages. Fail on the first mismatch or an incomplete run."""
    if len(expected) != 101 or expected[-1] != DONE:
        raise RuntimeError("Incomplete host result")
    count = 0
    for line in stream:
        line = line.strip()
        if not line.startswith("SAMPLE ") and line != DONE:
            continue
        if line != expected[count]:
            raise RuntimeError(f"Expected {expected[count]!r}, got {line!r}")
        if line == DONE:
            return count
        count += 1
    raise RuntimeError(f"ESP32-S3 stopped after {count} samples. See build/qemu/serial.log")


def main():
    host = BUILD / "native/TintaPaper/macos-arm64"
    binary = BUILD / "samples"
    subprocess.run(["xcrun", "clang", "-DTINTA_SAMPLES=1", "-std=c11", "-Wall", "-Wextra", "-Werror",
                    "-IFirmware/main", f"-I{host}/headers/TintaPaper", "Firmware/tests/protocol_test.c",
                    "Firmware/main/protocol.c", host / "libTintaPaper.a", "-lz", "-o", binary],
                   cwd=ROOT, check=True)
    expected = subprocess.check_output([binary], text=True).splitlines()
    args = ["qemu-system-xtensa", "-M", "esp32s3", "-m", "32M", "-nographic", "-no-reboot",
            "-nic", "none", "-monitor", "none", "-serial", "stdio",
            "-drive", "file=flash.bin,if=mtd,format=raw,snapshot=on",
            "-global", "driver=timer.esp32s3.timg,property=wdt_disable,value=true"]
    # Keep stdin open. QEMU closes the UART on EOF even if only reading output.
    with subprocess.Popen(args, cwd=BUILD / "qemu", stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, text=True, errors="replace") as guest:
        timeout = Timer(60, guest.kill)
        timeout.start()
        try:
            with (BUILD / "qemu/serial.log").open("w") as log:
                def lines():
                    for line in guest.stdout:
                        log.write(line)
                        yield line
                count = compare(expected, lines())
        finally:
            timeout.cancel()
            guest.kill()
    print(f"ESP32-S3 QEMU matched all {count} Mac samples (state, edition and two frame CRCs).")


if __name__ == "__main__":
    main()
