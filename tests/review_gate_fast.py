"""Run the gate decision matrices used by the standalone test suites."""

from pathlib import Path
import runpy
import sys
import unittest


if __name__ == "__main__":
    tests = Path(__file__).resolve().parent
    sys.path[:0] = [str(tests), str(tests / "lib"), str(tests.parent / "scripts")]
    from record_signals_cases import GitRead, RecordBytes, RecordDiff
    from review_delivery_cases import ReviewDelivery
    from review_onboarding_cases import GitHubReadback, OnboardingDeclaration, OwnerReadback

    producers = runpy.run_path(str(tests / "pr-review-producer-cases.py"),
                               run_name="pr-review-producer-cases")["ProducerReplay"]
    cases = (OnboardingDeclaration, GitHubReadback, OwnerReadback, producers, ReviewDelivery,
             RecordBytes, RecordDiff, GitRead)
    suite = unittest.TestSuite(unittest.defaultTestLoader.loadTestsFromTestCase(case) for case in cases)
    sys.exit(not unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful())
