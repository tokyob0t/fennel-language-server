<!--
PR titles follow Conventional Commits, e.g. `feat(lsp): add workspace/symbol`
or `fix(analyzer): ...`. Keep the description focused on what the user can now
do, and mention the roadmap item or upstream ticket it relates to.
-->

## What

<!-- What can the user do now that they could not do before? -->

## How

<!-- Implementation notes, if the diff does not speak for itself. -->

## Try it

```sh
make test
```

## Checklist

- [ ] `make test` passes
- [ ] `make selflint` is clean
- [ ] `make check-lint-docs` is clean
- [ ] New behaviour has tests
- [ ] `changelog.md` has an entry under `### Features`, `### Bug Fixes`, or `### Changes`
- [ ] Documentation updated when a lint, config key, or CLI flag is added

## Related

<!-- Closes #NN, roadmap item F1.2, upstream ticket, or "none". -->
