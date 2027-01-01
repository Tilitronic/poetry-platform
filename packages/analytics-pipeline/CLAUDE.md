# analytics-pipeline

Background analysis of changed poems. Design: `architecture.md` section 6.

- `src/daemon/cron.py`, `src/core/numpy_calc.py` and `src/db/uow.py` hold only docstrings; NumPy is not yet a dependency.
- `src/` has no `__init__.py` on purpose, and a test enforces it.
