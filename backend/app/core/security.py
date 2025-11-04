from passlib.context import CryptContext

# Bcrypt has a 72-byte limit for passwords
BCRYPT_MAX_PASSWORD_LENGTH = 72

pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")


def _truncate_password_for_bcrypt(password: str) -> str:
    """Truncate password to 72 bytes for bcrypt compatibility
    
    Bcrypt has a hard limit of 72 bytes. This function ensures passwords
    are truncated to this limit before hashing/verification.
    """
    if not password:
        return password
    
    # Convert to bytes to check length
    password_bytes = password.encode('utf-8')
    
    # If password is already within limit, return as-is
    if len(password_bytes) <= BCRYPT_MAX_PASSWORD_LENGTH:
        return password
    
    # Truncate to 72 bytes
    # We need to be careful not to cut in the middle of a multi-byte character
    truncated_bytes = password_bytes[:BCRYPT_MAX_PASSWORD_LENGTH]
    
    # Try to decode, but if we cut in the middle of a multi-byte UTF-8 character,
    # we need to remove incomplete bytes at the end
    while truncated_bytes:
        try:
            return truncated_bytes.decode('utf-8')
        except UnicodeDecodeError:
            # Remove the last byte and try again (it might be part of a multi-byte character)
            truncated_bytes = truncated_bytes[:-1]
    
    # Fallback: if we can't decode at all, return empty string
    # This should never happen, but better safe than sorry
    return ""


def verify_password(plain_password: str, hashed_password: str) -> bool:
    """Verify a password against a hash"""
    # Truncate password to 72 bytes if necessary (bcrypt limit)
    truncated_password = _truncate_password_for_bcrypt(plain_password)
    return pwd_context.verify(truncated_password, hashed_password)


def get_password_hash(password: str) -> str:
    """Hash a password"""
    # Truncate password to 72 bytes if necessary (bcrypt limit)
    truncated_password = _truncate_password_for_bcrypt(password)
    return pwd_context.hash(truncated_password)

