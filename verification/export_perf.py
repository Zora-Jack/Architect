"""Export a clean performance project from the committed exp22 tree."""

import argparse
import io
from pathlib import Path
import shutil
import subprocess
from zipfile import ZipFile


def export(destination):
    root = Path(__file__).resolve().parents[1]
    archive = subprocess.check_output(
        ["git", "archive", "--format=zip", "HEAD", "myCPU", "soc_verify",
         "func", "gettrace", "verification/perf", "verification/cache_check.sv"],
        cwd=root,
    )
    overlay = "verification/perf/"
    with ZipFile(io.BytesIO(archive)) as files:
        if files.read(overlay + "func/obj/test.meta").strip() != b"perf":
            raise ValueError("Missing performance firmware descriptor")
        destination.mkdir(parents=True, exist_ok=False)
        for item in files.namelist():
            if item.endswith("/") or item.startswith(("func/obj/", "gettrace/golden_trace")):
                continue
            target = destination / item.removeprefix(overlay)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(files.read(item))
    traces = destination / "gettrace"
    shutil.copyfile(traces / "golden_trace_coremark.txt", traces / "golden_trace.txt")
    print(destination / "soc_verify/soc_axi/run_vivado")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path, help="new directory for the performance build")
    export(parser.parse_args().destination.resolve())
