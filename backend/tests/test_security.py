"""
Project PARAKH — Security & File Validation Tests

Per §46: Unauthorized access, file validation checks, malicious upload rejection.
"""

import pytest

from app.core.exceptions import FileValidationError
from app.security.file_validator import FileValidator


def test_file_validator_rejects_empty():
    with pytest.raises(FileValidationError):
        FileValidator.validate_image_upload(b"")


def test_file_validator_rejects_disallowed_mime():
    pdf_bytes = b"%PDF-1.4 header text data"
    with pytest.raises(FileValidationError):
        FileValidator.validate_image_upload(pdf_bytes)


def test_file_validator_rejects_embedded_scripts():
    fake_img = b"\xff\xd8\xff<script>alert('xss')</script>" + b"\x00" * 2000
    with pytest.raises(FileValidationError):
        FileValidator.validate_image_upload(fake_img)


def test_alembic_schema_covers_all_orm_tables():
    """Verify 001_initial_schema models all active SQLAlchemy ORM tables."""
    from pathlib import Path
    import app.models  # noqa: F401
    from app.db.postgres import Base

    migration_file = (
        Path(__file__).resolve().parent.parent
        / "alembic"
        / "versions"
        / "001_initial_schema.py"
    )
    migration_src = migration_file.read_text(encoding="utf-8")
    for table_name in Base.metadata.tables:
        assert f'"{table_name}"' in migration_src, f"Missing table {table_name} in 001_initial_schema.py"
