#!/usr/bin/env bash
# Ignore active environments and packages in a nearby .venv. Nested test
# fixtures also find this interpreter as python3 on PATH.
unset UV_PYTHON_PREFERENCE UV_MANAGED_PYTHON UV_NO_MANAGED_PYTHON VIRTUAL_ENV CONDA_PREFIX
exec uv run --isolated --no-project --managed-python --python 3.15 python "$@"
