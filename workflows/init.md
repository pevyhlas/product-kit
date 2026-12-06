# Adoption

**Inputs**: repository, owner intent, installed kit.
**Writes**: `.prdkit/memory/constitution.md`, the first `specs/` files.
**Result**: a filled constitution, a current spec, open owner questions.

Use the installation mode recorded in `.prdkit/.manifest`. For an offline project, install
with `init.sh --host none` from local kit source and commit the installation and policy on the
local integration branch. GitHub is the default when no host is recorded.

When the manifest says `spec-root: self`, start with the split product and architecture
summaries. When it names a repository, fill this repository's constitution and policy and
create only the part files already allocated to it by the root. Do not copy the root's
summaries or topics or create `specs/SPEC.md`. Keep change records, numbering, and history
local. See [Spec ownership across repositories](spec.md#ownership-across-repositories).

Run `.prdkit/scripts/bash/doctor.sh`; stop if it reports unsupported kit formats. Infer stack, commands and present behavior from the repository; ask only about purpose,
authority and real constraints, each with a recommendation. Fill the constitution from its
template without broadening the owner's instructions; remove the Rigor marker only after the
owner chooses the value. With no `spec-root`, start a small product in `specs/SPEC.md`
(`.prdkit/templates/spec-template.md`), a larger one in `product.md` and `architecture.md`
(`.prdkit/templates/product-template.md`, `.prdkit/templates/architecture-template.md`),
describing what is true now, inferred intent as `hypothesis`. Report what was created, inferred
and still needs a decision.

For a project that opts into a separate UI design summary, use
`.prdkit/templates/design-template.md` for `specs/design.md` ([spec.md](spec.md#layout)).
The installer ships the template, not the spec file.
