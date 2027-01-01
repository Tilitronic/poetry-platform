# api-server

FastAPI service for storage and sign-in. Design: `architecture.md` sections 4 and 8.

- No FastAPI app or entry point exists yet; `app/core/auth.py` and `app/db/postgres.py` hold only docstrings.
- `app/` has no `__init__.py` on purpose, and a test enforces it; imports work through `pythonpath` in `pyproject.toml`.
