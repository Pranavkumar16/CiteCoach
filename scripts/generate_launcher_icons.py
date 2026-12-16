"""Regenerate vector-derived Android icons after npm install --no-save @resvg/resvg-js."""
from pathlib import Path
import subprocess
subprocess.run(['node','scripts/render-icon.cjs'],cwd=Path(__file__).resolve().parents[1],check=True)
