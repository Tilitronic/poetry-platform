"""Run the tests of the record shapes and of every finished task (its marker is slices/<task>.done)."""

import subprocess
import sys
from pathlib import Path

PACKAGE = Path(__file__).parent.parent

finished = [f"tests/test_{marker.stem.replace('-', '_')}.py" for marker in sorted(PACKAGE.glob("slices/*.done"))]
command = [sys.executable, "-m", "pytest", "-q", "-p", "no:cacheprovider", "tests/test_contract.py", *finished]
sys.exit(subprocess.run(command, cwd=PACKAGE, check=False).returncode)
