"""RED stub for plan 14.1-15 task 2: the names exist, nothing is implemented."""

PREREG_RELATIVE = "docs/data/verdict/preregistration.json"
REQUIRED_KEYS = frozenset()


class PreregError(Exception):
    pass


def validate(document):
    return None


def file_sha256(path):
    return ""


def require_committed(path, root=None):
    return ""


def verify_model_unchanged(document, root=None):
    return None


def main(argv=None):
    return 1
