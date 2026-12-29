---
title: "git-cross: CRISPR Tool for Your Git Repository's DNA"
date: 2026-12-08T10:00:00+01:00
tags: ['git', 'tooling', 'devops']
draft: false
---

> **Subtitle: Vendor one subdirectory without submodules — real files in your tree, upstream state beside them**

---

## The problem

You want a directory from another repository inside yours: a docs set, a
library, an app template. You want to read and edit those files with normal
tools, commit them with normal `git`, and refresh them when upstream moves.
There is no pleasant way to do this today:

- **Submodule** — keeps only a gitlink. Editors and CI do not see the files until
  someone initialises it; you cannot simply edit what you vendored and commit it.
- **Subtree merge** — gives you real files, but mixes upstream history into your
  own repository permanently, and every sync is a merge you have to think about.
- **Copy** — gives you real files and no provenance. Next refresh is a manual
  diff, and upstream's changes are gone the moment you overwrite.

[`git-cross`](https://github.com/epcim/git-cross) is a small tool for exactly
this case. It brings the directory in as **real files**, tracked by **your**
repository, and keeps the upstream relationship in a separate place that you can
update on demand. It is not a dependency manager and not a replacement for Git;
it is a new tool for everyone who has ever pasted files out of another repo and
lost track of them.

If you like a biological metaphor: it is **CRISPR for your Git repository** —
cut one gene (a subdirectory) out of an upstream genome, splice it into yours,
edit it there, and still pull upstream's mutations when they land. Neither
genome is altered where it does not have to be.

---

## Wait, why not just use X?

What each option actually gives you:

| | Files visible in your tree | Edits are yours | `update` pulls upstream | No history mixing |
| --- | --- | --- | --- | --- |
| Submodule | until initialised, no | awkward | yes | yes |
| Subtree | yes | yes | via merge | **no** |
| Copy | yes | yes | **no** | yes |
| **git-cross** | **yes** | **yes** | **yes** | **yes** |

The trade-off it adds is one directory of state (`.cross/`): a standalone gitdir
per cross. Delete `.cross/` and the files in your tree do not move; run
`git cross update` and the state is rebuilt from the `Crossfile`.

---

## How it works — the mental model

One cross has two halves that never mix:

```text
upstream repo:path  ──►  .cross/worktrees/<remote>/<patch>/   (bare gitdir)
                     └─►  vendor/lib/                          (your real files)
```

- **`.cross/…`** is upstream's repository: its objects, refs, remotes. Every
  `git cross status`/`diff`/`log` in the crossed directory runs against this
  gitdir.
- **`vendor/lib`** is plain files. No `.git` inside it, so nothing is a submodule.
  Your editor, your CI, your AI tools just see files, and plain `git` in that
  directory means *your* repository.
- **`Crossfile`** is the declaration — plain data, two line kinds:

```bash
cross use docs https://github.com/example/docs.git      # alias
cross set docs:main:guides vendor/docs                  # remote:branch:path → local
```

From v0.6 a subdirectory cross is **subtree-rooted**: `docs:main:guides
vendor/docs` places the *content* of `guides` directly in `vendor/docs` — no
`guides/` prefix inside. A whole-repo cross (`docs:. vendor/docs`) brings the
upstream root with everything in it.

---

## Using it — a real cycle

Build and install the Go CLI from the repository (`just install`, or
`go build` and a `git config --global alias.cross` — the README has both). Then:

```bash
# 1. register upstream and the path you want
git cross use docs https://github.com/example/docs.git
git cross set docs:main:guides vendor/docs
#   ==> Setting cross docs:main:guides -> vendor/docs
#   ==> Cloning upstream into .cross/worktrees/docs/vendor_docs (bare)...

# 2. commit the files as your own
git add vendor/docs
git commit -m "vendor: docs guides from upstream"
```

Now the everyday loop — edit, upstream moves, pull it in:

```bash
# edit like normal files
$ echo "Local note." >> vendor/docs/guide.md

# what changed locally, in both contexts
$ cd vendor/docs
$ git status --short        # your repo:  M guide.md
$ git cross diff --stat     # upstream context: guide.md | 1 +
$ git cross log --oneline -3

# days later: upstream published something new
$ git cross update
#   ==> Updated vendor/docs

# commit the merged result as usual
$ git add vendor/docs && git commit -m "vendor: refresh docs"
```

`update` never commits for you. It fetches upstream into the cross's gitdir and
does a three-way apply of your committed edits on top, staged in your repo. If
the same lines changed on both sides you get conflict markers in the crossed
directory; fix them, then:

```bash
git cross resolve --continue      # verify and let the mirror follow
# or: git cross resolve --abort   # return the directory to HEAD
```

Useful switches of the same command:

| Command | What it does |
| --- | --- |
| `git cross update` | 3-way apply; conflict markers stay for you to resolve |
| `git cross update --no-resolve` | upstream wins every collision, no markers |
| `git cross update --force` | adopt a directory whose `.cross` state was lost (stashes dirty dirs first) |
| `git cross ls` | all crosses in this repo (`--raw` = script-safe) |
| `git cross del <path>` | remove one cross (gitdir + directory + entries) |
| `git cross wipe [remote]` | drop a remote's metadata and gitdirs; crossed dirs stay on disk |

---

## What it offers beyond "vendored files"

**Two contexts in one directory.** That is the feature the whole design turns
on:

| Inside `vendor/docs` | Means |
| --- | --- |
| `git status`, `git commit`, `git branch` | *your* repository |
| `git cross status`, `git cross diff`, `git cross log` | *upstream's* repository |
| `git cross pull -r` | advance upstream, keep your edits |
| `git cross push` | send your subdirectory change back upstream |

Outside a crossed directory the passthrough fails early instead of acting on
your repository — so you never wonder which repo you just diffed.

**Sending a change upstream.** `git cross push` builds the graft: upstream's
tree with only your subdirectory replaced, committed on upstream's tip. It
refuses when upstream also changed that path (`pull -r first, then push`). If
you only want local overlays and never contribute, this is simply unused.

**Conflict memory.** `rerere` is enabled in the cross's state (and by
`git cross cfg`), so a conflict resolution you did once is replayed when the same
upstream change arrives again.

**Independent copies.** Every cross has its own gitdir. You can set the same
upstream path into two local directories and edit them independently; updating
one never touches the other.

**A disposable state directory.** `rm -rf .cross` does not touch your files.
The next `git cross update` re-adopts the directories from the `Crossfile` — it
asks before touching existing content (`[p]` preserve local, `[y]` re-initialize;
`--force` auto-answers yes and stashes dirty dirs first).

**Shell glue.** `eval "$(git cross comp bash)"` installs completions and the
`xcd`/`gxenv` wrappers (`fish` and `zsh` supported); `git cross env --json`
prints the cross paths for scripts, `--fish` prints `set -gx`.

---

## Safety and honest limits

- `update` refuses over **unstaged** edits under the crossed path; it never
  destroys uncommitted work. It also refuses early when untracked files would be
  overwritten, listing the paths.
- `update --force` never touches a **healthy** registered cross — it exists only
  for directories whose `.cross` state is lost.
- It is a vendoring tool, **not a dependency manager**: no lockfile arithmetic,
  no version solver, no transitive graph. If you need those, use a package
  manager.
- Updates are merges: a long-lived fork of a fast-moving upstream remains a merge
  burden — but a visible one, in your own history.
- The Go binary is the only complete implementation; the Just/Fish variant is a
  reference for core commands. The Rust implementation was removed in 0.5.1.
- **0.6.x** changed subdirectory crosses to the subtree-rooted layout, added the
  graft push and intercepted `pull -r`, made a single `git cross update` migrate
  a pre-0.6 mirror in place, and taught root resolution to find a registry nested
  inside another repository. Existing whole-repo crosses are unchanged.

---

## Links

- Repository and README: <https://github.com/epcim/git-cross>
- How it works: [`README.md` — How It Works](https://github.com/epcim/git-cross/blob/master/README.md#how-it-works)
- Tutorials: [local overlays and upstream contribution](https://github.com/epcim/git-cross/blob/master/docs/tutorials/local-overlays-and-upstream.md) · [migrating a private fork](https://github.com/epcim/git-cross/blob/master/docs/tutorials/migrating-private-fork-to-git-cross.md) · [splitting one repo into upstream and private](https://github.com/epcim/git-cross/blob/master/docs/tutorials/split-repo-into-upstream-and-private.md) · [whole upstream into a local dir](https://github.com/epcim/git-cross/blob/master/docs/tutorials/whole-upstream-into-local-dir.md)
- Crossfile examples: [`examples/`](https://github.com/epcim/git-cross/tree/master/examples)
- Changes and current version (`0.6.2`): [`CHANGELOG.md`](https://github.com/epcim/git-cross/blob/master/CHANGELOG.md)

> [!TIP]
> If you remember one thing: the directory you vendored is normal files in your
> normal repository. Everything else — upstream objects, remotes, conflict state
> — lives in `.cross/`, and `.cross/` is disposable.
