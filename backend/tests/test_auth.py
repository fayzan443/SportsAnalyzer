import pytest
from app.core.security import create_access_token, get_password_hash, verify_password


def test_password_hashing():
    hashed = get_password_hash("testpassword123")
    assert verify_password("testpassword123", hashed)
    assert not verify_password("wrongpassword", hashed)


def test_access_token_creation():
    from uuid import uuid4
    uid = uuid4()
    token = create_access_token(uid)
    assert isinstance(token, str)
    assert len(token) > 20
