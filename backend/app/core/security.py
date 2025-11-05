from passlib.context import CryptContext

# Use pbkdf2_sha256 - simpler, no 72-byte limit, more reliable, no bcrypt compatibility issues
# pbkdf2_sha256 is a secure password hashing algorithm without bcrypt's limitations
# Note: Existing accounts with bcrypt hashes will need to reset their passwords
pwd_context = CryptContext(schemes=["pbkdf2_sha256"], deprecated="auto")


def verify_password(plain_password: str, hashed_password: str) -> bool:
    """Verify a password against a hash using pbkdf2_sha256"""
    return pwd_context.verify(plain_password, hashed_password)


def get_password_hash(password: str) -> str:
    """Hash a password using pbkdf2_sha256 (new accounts)"""
    # Explicitly use pbkdf2_sha256 for new passwords
    return pwd_context.hash(password, scheme="pbkdf2_sha256")

