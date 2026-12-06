# Fork notes

This repository is `fennel-language-server`, a fork of
[`fennel-ls`](https://git.sr.ht/~xerool/fennel-ls) that is diverging from
upstream. See the [README](../README.md) for the feature overview.

## Remotes

| Remote | URL | Purpose |
|--------|-----|---------|
| `origin` | `https://github.com/tokyob0t/fennel-language-server` | this fork |
| `upstream` | `https://git.sr.ht/~xerool/fennel-ls` | reference implementation |

## Integrating upstream

`main` is the fork's integration branch, not a read-only mirror. Upstream is
fetched and reviewed:

```sh
git fetch upstream
git log --oneline main..upstream/main
git diff main...upstream/main
```

Integrate deliberately: open a PR that merges or cherry-picks the upstream
changes, run CI, and resolve conflicts against the fork's features. Do not
fast-forward over the fork's history.

## Repository policy

- Feature work happens on `<type>/<slug>` branches and lands through PRs.
- `main` is protected: the required checks are the test matrix (LuaJIT and Lua
  5.1–5.4) plus `selflint`.
- Conventional Commits for PR titles; one feature per PR.
- Repository metadata (issue and PR templates) may be committed directly when
  that is explicitly requested.

## Releases

Releases are tag-driven:

1. Put the version in `src/fennel-ls/utils.fnl`, add a `## <version> / <date>`
   section to `changelog.md` (the release workflow uses it as the release
   body), and merge the PR with the subject `Release <version>`.
2. Tag the merge commit and push the tag:
   ```sh
   git tag -a 0.2.5 -m "Release 0.2.5"
   git push origin 0.2.5
   ```
3. The `Release` workflow tests the tag, builds
   `fennel-ls-<version>.tar.gz` with the executable and docs, and publishes it
   with a SHA-256 checksum.
4. Bump `src/fennel-ls/utils.fnl` to the next `-dev` version.

Tags with a `-` suffix (e.g. `0.3.0-rc.1`) are published as prereleases and
must have a matching changelog section.

## Sending changes upstream

If a change is general enough for upstream `fennel-ls`, prepare it as a patch
series against `upstream/main` and send it to the upstream mailing list.
Fork-only work (CI/CD, repository policy, branding) stays here.

## Binary name

The executable is still `fennel-ls`, so existing editor configurations keep
working. `fennel-language-server` is the project and repository name.
