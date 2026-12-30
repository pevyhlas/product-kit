# Closed-change history

Find an original close with `git log --diff-filter=A -- .prdkit/history/log/<id>.md`.
Each row points to the reviewed pre-close commit.

- 2026-12-30 compaction: Folded 029–036 and 038 into this log. All entries remain live.
- 2026-12-30 038-ci-edits: Run full Linux CI on PR edits and report the required test — R-12 — implemented for #490 — commit ae761b562ce3cd8dc9babb7c102f9f4d2e1e7534
- 2026-12-30 036-record-sweep: Prepare merged closes and verify cleanup sweeps — P2, P3 — implemented #459 #464 — commit e1a66e4f7f4f7aaa13671254b5d495278cc836c1
- 2026-12-30 035-guard-readiness: Synchronize shutdown and report queue startup failures — P5.I-01 — fixture coverage; startup cause open #363 — commit 15a91eb529a5781ab5a0038acde8e4c8b550bf8a
- 2026-12-29 034-release-3142: Prepare 3.15.0 and document breaking reviewer setup changes — P4.B-07 — tested — commit f101493deb8d887852e53f5c44620c64c0693984
- 2026-12-29 032-policy-trial: Compare rule visibility across policy layouts — P3.B-02 — tested — commit 86bbdbc8ae083440b14d216742462f2c22c400cc · **Tags**: review
- 2026-12-29 031-nested-reading: Inventory nested supporting documents — P6.B-01 — implemented — commit 5c4523fc780d02e4fcf441d4efdc237bf449815a · **Tags**: diagnostics
- 2026-12-29 030-review-handoff: Recheck a prepared review at launch — P5.B-03 — implemented — commit 8d4896ebc7ba7bc67257fb8b391cec90f502f89b · **Tags**: review
- 2026-12-29 029-review-journeys: Trace shared journey promises — P3.B-02 — implemented — commit 7dacc374f8db9409c223a9feff9b9d1a943dcc72 · **Tags**: navigation
- 2026-12-28 033-fold-history: Fold nine source entries and preserve review locators — P2.I-02 — verified — #480 — commit 84a1af53b19eacd98999f00800bd3bd2905b2de8
- 2026-12-28 compaction: Folded 016, 017 and 022–028 into this log. All entries remain live.
- 2026-12-28 028-review-severity: Compare assignment rigor with trusted policy — P5.B-03 — implemented — commit d946d49f040f22bb843ed955fece2bfce4b8f4c0 · **Tags**: review
- 2026-12-28 027-review-reasons: Explain each review starting point — P3.B-01 — implemented — commit a63d41f282274c2ea3c7a4f50046ee4d1aaf7e24 · **Tags**: review
- 2026-12-27 026-review-ranking: Separate reading order from assignment identity — P3.B-02 — implemented — commit c2bf9302dbc0b92184f0e6cf2dfe22a816712f43 · **Tags**: review, navigation
- 2026-12-20 025-release-3141: Release Product-Kit 3.14.1 with durable Direction — R-05, R-13 — prepared — #460 — commit c64be73899e84f2c3b02624cb9e423afd7059b15
- 2026-12-20 024-durable-direction: Support durable Direction across stages — R-08, P2.B-06 — implemented — #460 — commit 9cb5ff23f68a7078e1cec8881f2f743d2be590aa
- 2026-12-19 023-release-3140: Prepare 3.14.0 with GitHub migration guidance — R-05, R-13 — #455 — commit 8e92c22bd9e9a0ca4c0fd5ed09808d6a6ce169fd
- 2026-12-18 022-fold-history: Fold nine entries with their review locators intact — P2.I-02 — verified — #448 — commit 657d99a72325033421ba9c16a5c4b43cb83aed01
- 2026-12-18 017-owner-scope: Separate technical review from owner decision scope — P3, P5, P6 — advisory only — #446 — commit fdce02f3127ce1a258664e69f9119975e43fab20
- 2026-12-18 016-delivery-facts: Show live PR facts and export evidence locators — P2, P3, P5 — implemented — #446 — commit 5a97151e3d3082a08497ae7c18b13002bab2037a
- 2026-12-18 compaction: Folded 010–015 and 019–021 into this log. All entries remain live.
- 2026-12-18 021-evidence-scope: Check scope and freshness of shared evidence — R-11 — implemented — #446 — commit 7ca69f3d4435f92f7f8c3ff5e9715577ca161df4 · **Tags**: evidence
- 2026-12-18 020-upgrade-impact: Preview skipped releases before choosing a pin — R-05, R-13 — implemented — #446 — commit 958a51c768f9891e94364bdd3f55a51688820f56
- 2026-12-18 019-spec-only: Start with one project-owned spec and add delivery later — R-05, R-13 — implemented — #446 — commit 2ca9fa81f7e4a60219e977960a65a079a1254ddd
- 2026-12-18 015-policy-reading: Compare policy reads without waiving obligations — P3.B-02 — implemented — #446 — commit 1132b86481d610bc969e902f07b3929777e2c442
- 2026-12-18 014-current-direction: Show direction and flag changes to its basis — R-08, P2.B-06 — implemented — #446 — commit 2d60c50691ea5467e93500a71725b456606a5485
- 2026-12-18 013-lens-packs: Focus review lenses on affected parts and follow-up changes — R-11 — implemented — #444 — commit 17f1b7a65358d4a863721f2a1d558483b2a60ce4
- 2026-12-17 012-fold-history: Fold 001–009 without losing reviewed commit references — #440 — commit df91dde04582289ca248222442189663275c2fdf
- 2026-12-17 011-advisory-freshness: Authenticate final advisory reads — #356 — installer stays isolated — commit 65c0dd56f994ba816906efd8014331cb58bae764
- 2026-12-17 010-direct-governance: Share governance paths and offer direct-only review — #438, #439 — commit 0d3203152bd4918183bcaf2d82433afd3ad7255d
- 2026-12-17 compaction: Folded 001–009 into this log. All entries remain live.
- 2026-12-15 009-owner-decisions: Explain adoption and review tradeoffs for owners — R-13 — documented — #436 — commit db110fdfa15714a51dd22ebe9a7493767dcc171a
- 2026-12-15 008-release-3122: Prepare 3.13.0 with policy heading migration — R-05 — verified for release review — #434 — commit 55f67bb37814bb48adbaa8c21814794090a2be1d
- 2026-12-15 007-policy-documents: Bind policy documents to the constitution — P7.I-01 — implemented — #432 — commit 00de1f1e9ae172b79464543ed3aa2c2eb69f9784
- 2026-12-14 006-review-guidance: Keep dispatch optional and use adopted review procedures — R-04 R-05 R-06 — corrected (#429) — commit a5740a5d57341935f547dcc7925c7ba57091f16d
- 2026-12-14 005-product-direction: Connect product direction, design and delivery capabilities — R-07 to R-12 — clarified (#428) — commit bf74095534a821a54aa218e392ccd3b8ede0fbf1
- 2026-12-14 004-source-review: Report final-head source review obligations — R-04 R-06 P3 P4 — advisory (#356) — commit 6dab6541284652aef58a9a52bc458faceb9c69dc
- 2026-12-14 003-agent-read-cost: Avoid duplicate agent reads and narrow focused status work — R-02 R-03 R-04 R-05 Q-03 — implemented (#423) — commit 02a83f9aaa58db55b8581577436fa222aaba5f1e
- 2026-12-14 002-release-3121: Prepare 3.12.1 release — R-04 R-05 P4 — verified locally, publication pending (#424) — commit 5968a80df55dc2dc15a84a8729f6111f69599db6
- 2026-12-14 001-agent-workflows: Simplify agent workflows and verify review evidence — R-02 R-03 R-04 P1–P4 — implemented (#420) — commit b8dc2b7e1fadf7735bf325560befc9b69a572e10
