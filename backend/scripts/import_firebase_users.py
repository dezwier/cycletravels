"""Move pre-Firebase profiles into Firebase Auth, keeping their passwords.

Each profile with a password hash and no firebase_uid becomes a Firebase user
whose uid is the profile id, with the same email and password (Firebase imports
passlib pbkdf2_sha256 hashes as PBKDF2_SHA256). Then the profile stores the uid,
so the rider signs in to the same profile. Nothing is deleted.

    python -m scripts.import_firebase_users          # dry run: list what would happen
    python -m scripts.import_firebase_users --apply  # import

Needs DATABASE_URL and FIREBASE_SERVICE_ACCOUNT_JSON (project cycletravels-lfd).
"""

from __future__ import annotations

import argparse
import base64
from collections import defaultdict

from app.core.firebase_auth import firebase_app
from app.db.base import *  # noqa: F401,F403  (register every model)
from app.db.session import SessionLocal
from app.models.profile import Profile


def ab64_decode(value: str) -> bytes:
    """passlib's 'adapted base64': '.' for '+', no padding."""
    value = value.replace(".", "+")
    return base64.b64decode(value + "=" * (-len(value) % 4))


def parse_pbkdf2_sha256(hashed: str) -> tuple[int, bytes, bytes]:
    """(rounds, salt, hash) of a passlib '$pbkdf2-sha256$rounds$salt$hash' string."""
    parts = hashed.split("$")
    if len(parts) != 5 or parts[1] != "pbkdf2-sha256":
        raise ValueError("not a passlib pbkdf2_sha256 hash")
    return int(parts[2]), ab64_decode(parts[3]), ab64_decode(parts[4])


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--apply", action="store_true", help="import (default: dry run)")
    args = parser.parse_args()

    from firebase_admin import auth

    db = SessionLocal()
    try:
        profiles = (
            db.query(Profile)
            .filter(Profile.firebase_uid.is_(None), Profile.hashed_password.isnot(None))
            .all()
        )
        by_rounds: dict[int, list[tuple[Profile, auth.ImportUserRecord]]] = defaultdict(list)
        for profile in profiles:
            try:
                rounds, salt, digest = parse_pbkdf2_sha256(profile.hashed_password)
            except ValueError as exc:
                print(f"skip {profile.email}: {exc}")
                continue
            record = auth.ImportUserRecord(
                uid=str(profile.id),
                email=profile.email,
                email_verified=False,
                display_name=profile.full_name or None,
                password_hash=digest,
                password_salt=salt,
            )
            by_rounds[rounds].append((profile, record))

        total = sum(len(batch) for batch in by_rounds.values())
        print(f"{total} profile(s) to import")
        if not args.apply:
            for batch in by_rounds.values():
                for profile, _ in batch:
                    print(f"  would import {profile.email} as uid {profile.id}")
            print("dry run: pass --apply to import")
            return

        firebase_app()
        imported = 0
        for rounds, batch in by_rounds.items():
            for start in range(0, len(batch), 1000):
                chunk = batch[start : start + 1000]
                result = auth.import_users(
                    [record for _, record in chunk],
                    hash_alg=auth.UserImportHash.pbkdf2_sha256(rounds=rounds),
                )
                failed = {error.index: error.reason for error in result.errors}
                for index, (profile, _) in enumerate(chunk):
                    if index in failed:
                        print(f"  failed {profile.email}: {failed[index]}")
                        continue
                    profile.firebase_uid = str(profile.id)
                    imported += 1
                db.commit()
        print(f"imported {imported} of {total}")
    finally:
        db.close()


if __name__ == "__main__":
    main()
