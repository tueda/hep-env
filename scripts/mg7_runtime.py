#!/usr/bin/env python3
"""Set up MadGraph7 for the CLI and generated bin/generate_events scripts."""

# cspell:ignore EEXIST ENOTEMPTY execv
import errno
import os
import shutil
import sys
import tempfile
from pathlib import Path


def initialize() -> None:
    """Initialize MG7 on existing data mounts and keep writes out of /opt."""
    data = Path("/data/mg7")
    if not data.is_dir():
        # Publish a complete directory even if several jobs start together.
        with tempfile.TemporaryDirectory(dir=data.parent, prefix=".mg7.") as tmp:
            defaults = Path(tmp) / "mg7"
            shutil.copytree("/opt/MG7/defaults", defaults, symlinks=True)
            try:
                defaults.rename(data)
            except OSError as error:
                if error.errno not in (errno.EEXIST, errno.ENOTEMPTY):
                    raise

    if not (data / "models").is_dir() or not (data / "mg7_configuration.txt").is_file():
        sys.exit(f"Missing MadGraph7 models or configuration in {data}")

    # Keep compiler selection local to the output, leaving Template/LO intact.
    os.environ.update(
        MADGRAPH_DATA=str(data),
        MA5_READ_ONLY="1",
        XDG_STATE_HOME="/data",
        XDG_CONFIG_HOME=str(data / "config"),
        XDG_CACHE_HOME=str(data / "cache"),
        PYTHONDONTWRITEBYTECODE="1",
    )


if __name__ == "__main__":
    initialize()
    command = "/opt/MG7/bin/madgraph"
    os.execv(command, [command, *sys.argv[1:]])  # noqa: S606
