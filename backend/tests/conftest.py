"""
Pytest configuration for LexIndia-AI backend test suite.

Ensures backend/ and repository root are on sys.path regardless of
the working directory from which pytest is executed.
"""

import sys
from pathlib import Path

TESTS_DIR = Path(__file__).resolve().parent
BACKEND_DIR = TESTS_DIR.parent
REPO_ROOT = BACKEND_DIR.parent

for p in [str(BACKEND_DIR), str(REPO_ROOT)]:
    if p not in sys.path:
        sys.path.insert(0, p)

