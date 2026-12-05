"""Case data for the future multi-repository gate tests. Emits TSV."""

from itertools import product


ROOT_STATES = ("readable", "unreadable")
RECORD_STATES = ("missing", "open", "specified", "closed", "branch-only")
REFERENCES = ("external", "malformed", "self", "unknown")

# All inputs outside this allowlist refuse.
ORACLE = {("readable", "specified", "external"): "pass"}


if __name__ == "__main__":
    for case in product(ROOT_STATES, RECORD_STATES, REFERENCES):
        print(*case, ORACLE.get(case, "refuse"), sep="\t")
