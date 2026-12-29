---
title: "CUE Configuration Kernel (Part 2/3): MXC Application Packages"
date: 2026-10-27T10:00:00+02:00
tags: ['cue', 'gitops', 'kubernetes', 'mxc', 'kluctl', 'devops']
draft: false
---

> **Subtitle: The contract, the defaults, the tests — and how to ship them**

---

> "Application configuration will never be unified. Deployment configuration must be."

In [Part 1]({{< ref "cue-configuration-kernel-part-1" >}}) we treated CUE as a
kernel: one type system that unifies values from many sources, validates them
against the mathematics of a lattice, and refuses to produce `⊥`. Thirteen
patterns for ingesting, constraining and sizing parameters.

The kernel answers *can these values be combined at all?* It does not answer
the next question: **what do you actually ship?**

A kernel is not an artifact. Once configuration compiles, the useful unit stops
being a values file or a chart and becomes an **application package**: the
contract for one application, its defaults, its sizes, its tests, and the
instructions every deployment engine needs to run it. This part is about that
unit — how to write one, and how to publish it so somebody else can use it.
Part 3 takes a package and wires it into a real cluster.

> [!NOTE]
> Part 1 covered CUE itself and the thirteen design patterns; everything here
> assumes that vocabulary — unification, defaults `*x | y`, closed structs,
> `⊥` — without re-teaching it.

---

## MXC is a compiler, not an engine

Before the shapes, one correction worth stating early, because the project's own
name invites the wrong reading. **MXC compiles parameters. It does not deploy.**
It replaces neither Helm, nor Kustomize, nor Kluctl, nor Flux, nor Crossplane; it
sits *upstream* of them and hands each one the output it consumes.

```
┌────────────────────────────────────────────────────────────┐
│  APPLICATION PACKAGE  (one app, versioned, shareable)      │
│  ─ contract: which chart / CRDs / documents                │
│  ─ defaults: values every consumer wants                   │
│  ─ flavors:  sizes, from nano to xlarge                    │
│  ─ schemas:  vendored from upstream, so values are typed   │
│  ─ tests:    assertions that run without a cluster       │
└─────────────────────────┬──────────────────────────────────┘
                          │  cue export
      ┌───────────────────┼───────────────────┐
      ▼                   ▼                   ▼
  Flux HelmRelease    Kluctl deployment   ArgoCD / other
```

The wrapping is MXC's. Everything inside is upstream's own grammar: a chart's
`values.schema.json`, a CRD, a `kustomization.yaml`. That is why an MXC package
can hold *any* application instead of only the ones somebody wrote a template
for.

---

## The package is the unit

Every GitOps stack converges on the same three-layer mess: a chart, a values
file for the chart, and an umbrella chart or Kustomize overlay that patches the
values for one environment. Three tools, three owners, no shared meaning.

The smallest useful package is barely an abstraction — one app, one upstream
chart, no cleverness. Here is one, written inline in the demo's cluster
inventory; a published package is the same definition, versioned on its own:

```cue
import "github.com/epcim/mxc/schema/mxc"

cluster: apps: infra: {
	traefik: mxc.#App & {
		appName: "traefik"
		kustomize: namespace: "kube-system"
		flux: helmChart: {
			repo:         "https://traefik.github.io/charts"
			chartName:    "traefik"
			chartVersion: "34.2.0"
			releaseName:  "traefik"
			namespace:    "kube-system"
		}
		ports: {
			web:       port: 80
			websecure: port: 443
		}
		values: deployment: replicas: 1
	}
}
```

Notice what is missing: no HelmRelease skeleton, no `apiVersion`, no
`metadata`, no `install: {createNamespace: true}`, no interval. Those are
generated. The package states intent; the adapter projects a complete object.

The line count is not the point. **The point is that this app definition is what
a package versions, tests and publishes** — not a chart reference buried in a
cluster directory. Walk-through:
[`demo/cluster-flux`](https://github.com/epcim/mxc/blob/main/demo/cluster-flux/README.md).

---

## No new dialect: vendored upstream schemas

The standard objection to "CUE for configuration" is that you end up inventing a
language nobody else speaks. The rule that prevents it is simple and strict:

> **We do not write custom CUE definitions for standard Kubernetes APIs.**

The schema comes from upstream, at a pinned revision, converted to CUE types
and vendored. `schema/catalog.cue` is the list of sources — one entry per
artifact (excerpt: two of the entries):

```cue
catalog: [...#Source] & [
	{
		type:     "json-schema"
		name:     "app-template"
		repo:     "bjw-s-labs/helm-charts"
		ref:      "app-template-4.6.2"
		path:     "charts/library/common/values.schema.json"
		artifact: "app-template"
	},
	{
		type:     "crd"
		name:     "helmrelease"
		repo:     "fluxcd/helm-controller"
		ref:      "v1.7.1"
		path:     "config/crd/bases/helm.toolkit.fluxcd.io_helmreleases.yaml"
		artifact: "helmrelease"
	},
]
```

`just schema::fetch` writes the artifact, `schema::convert` turns it into CUE,
`schema::sync` copies it into `module/schema/external/<tool>/<api-version>/` —
or into a package-local `schema/` directory when the types must travel with the
package.

Two properties carry all the value:

1. **Every ref is pinned to a tag or a commit.** `main`, `master` and `HEAD` are
   rejected by `just schema::validate`. A schema that floats is not a schema.
2. **The generated types stay closed.** An unknown key fails `cue vet` at the
   file and line that introduced it.

That second property is not academic. Helm accepts an unknown values key
silently: the release succeeds, the key deploys nothing, and nobody notices
until the feature is missing. A closed schema turns that silent failure into a
compile error.

Background:
[upstream schema vendoring](https://github.com/epcim/mxc/blob/main/README.md#%EF%B8%8F-upstream-chart--crd-schema-vendoring).

---

## Defaults that belong to the package

A package carries defaults. Those defaults are *typed*, and every one of them is
overridable — that is the difference between a default and a hardcode. In CUE a
soft default is a disjunction with a preferred member:

```cue
image: tag: string | *"1.2.3"
```

The consumer sets `tag` and the package follows; a value of the wrong type fails
compilation before anything renders.

Openness is the other half. A struct closed at the wrong level rejects the
consumer's own keys as "field not allowed"; a struct ending in `...` lets the
consumer extend without weakening the contract. The closed part stays the
*schema*; the open part is the *extension point*. Getting that split wrong is
the most common way a package becomes unusable by anyone but its author.

Defaults also have a direction. Values arrive from several levels — package,
stack, cluster — and the fold is per key, innermost wins, decided once before
projection (Part 3 walks through that fold). A package default is *the weakest
claim in the chain*, never the last word.

---

## Flavors that size

Sizing is where most stacks accumulate their worst copy-paste: every app has a
`resources:` block, every block is slightly different, and nobody remembers
which numbers were measured.

The core ships a preset table:

```cue
#ResourcePresets: {
	"nano": {
		requests: {cpu: "100m", memory: "128Mi"}
		limits: {cpu: "200m", memory: "256Mi"}
	}
	"small": {
		requests: {cpu: "250m", memory: "256Mi"}
		limits: {cpu: "500m", memory: "512Mi"}
	}
	"medium": {
		requests: {cpu: "500m", memory: "512Mi"}
		limits: {cpu: "1", memory: "1Gi"}
	}
	// ... large, xlarge, plus the environment tiers staging and prod
}
```

An app selects a tier by name and the model resolves the numbers:

```cue
worker: mxc.#App & {
	appName: "worker"
	kustomize: namespace: "infra"
	flavor:  string | *"prod"
	values: resources: mxc.#ResourcePresets[flavor]
}
```

This fixture declares no engine block, so nothing deploys it — it exists to show
the tier resolution. Add `flux: {}` or a chart block and an adapter projects the
same resolved numbers into a HelmRelease or deployment.

Two details make it more than a variable. `flavor` is a typed disjunction with a
default, so an app inherits its default unless overridden. And an unknown tier
name **fails compilation**, because the preset map has no wildcard.

When a chart needs a shape the shared table lacks, the package keeps a private
map and unifies itself through a struct alias:

```cue
S=#AppCore & {
	_flavor: {
		"small":  #ChartSpecificSmall
		"medium": #ChartSpecificMedium
	}
	flavor: string | *"medium"
	_flavor[S.flavor]
}
```

`_flavor` is private to the package and disappears at export. The consumer still
says `flavor: "small"`. One word of API surface, all the numbers inside the
package.

Background:
[scoped sizing & self-unifying merges](https://github.com/epcim/mxc/blob/main/README.md#-scoped-sizing-flavors--self-unifying-merges).

---

## Tests that run without a cluster

A package nobody can test is a package nobody will trust. Two conventions do the
work:

1. **`test/` is a separate CUE package.** It lives in a subdirectory, declares
   `package test`, and the model never imports it — so `cue vet -c=false .` on
   the model stays cheap and the fixtures are checked by their own invocation.
2. **Assertions are unification, not prose.** An excerpt from
   `demo/cluster-flux/check.cue` — every expectation is a CUE value:

```cue
package mxc

// The gate is `cue vet`. Every expectation is a CUE value: `actual & expected`
// fails when the value differs, and selecting a missing field fails the vet.
let _apps = adapters.flux.output.apps

assert: {
	// Facet projection matches the cluster values it is derived from.
	facetName: facet.clusterName & "cluster-flux-demo"
	facetEnv:  facet.environment & "development"
}
```

Any change to a value, a count, or the shape of the output fails the gate. The
negative case is caught earlier, by the closed generated types: a typo never
reaches a test because it does not compile.

```bash
just mxc::test::all
```

Three stages — core schemas and the model test gates, the Compose schema check,
and a cluster-directory vet — the same command in CI and on a workstation. One
trap: CUE reserves the `_test.cue` suffix; such files are excluded from normal
builds unless you ask for tests.

---

## Publishing: packages as OCI artifacts

Here is the step that changes the economics. A package is not a directory other
people copy; it is an OCI artifact, published under a version and consumed like
any dependency.

```bash
# validate the module, then dry-run the package coordinates
just mxc::test::alpha
just mxc::packages::package mxc v0.4.2
#   github.com/epcim/mxc@v0.4.2  <->  ghcr.io/epcim/mxc:v0.4.2

# push (needs GHCR_USER / GHCR_PAT; the recipe logs in itself)
just mxc::packages::publish mxc v0.4.2
```

Consumption is a normal module fetch in a fresh module:

```bash
cue mod get github.com/epcim/mxc@v0.4.2
```

```cue
import "github.com/epcim/mxc/schema/mxc"

cluster: apps: demo: {
	web: mxc.#App & {
		appName: "web"
		flavor:  "small"
	}
}
```

From that moment the consumer extends your package the way you built it: unify
with `&`, override deltas, add an engine block. If they need behaviour you did
not anticipate, they take a newer version — or vendor the package and fork it.

The honest limit: today this path is proven for the MXC module and the adapter
schema packages; a fully worked "publish my app package, consume it in a clean
module" walkthrough is not yet in the demos. The mechanics above are the same.

Full workflow:
[`docs/oci-publishing.md`](https://github.com/epcim/mxc/blob/main/docs/oci-publishing.md).

---

## Consuming: thin instance overrides

On the other side of `cue mod get`, a package is not useful until instantiated —
and the instance must be *deltas only*:

```cue
import _homarr "github.com/epcim/mxc-library/stacks/home/homarr"

cluster: apps: home: {
	homarr: _homarr.#Homarr & {
		appFqdn: "homarr.example.com"
	}
}
```

Everything else — image, port, exposure, persistence, RBAC overlays and the
engine selector — came from the package. The instance states the one thing the
consumer chooses here: *this address* (`appFqdn`); the stack itself supplies
`appName: "homarr"` and `kustomize.namespace: "home"`.

One honest label: `homarr` ships as a **stack** package in the companion
repository [`epcim/mxc-library`](https://github.com/epcim/mxc-library) — a
library of ready-made definitions built on the same primitives. The pattern is
identical for a package you author yourself; only the import path changes.
(That library is itself being republished from real cluster packages rather
than a curated catalogue — Part 3 ends with what that means.)

The boundary to respect: identity fields (`appName`, namespace, release name)
must resolve to a **concrete value before projection**, because the output trees
are keyed by them. A package may fix identity (the `homarr` stack does) or offer
soft defaults (`string | *"..."`) — but every instance must make them concrete.
An unresolved package-level default yields two competing defaults at the
projection key, and the message — "unresolved disjunction" — does not mention
identity at all.

---

## What Part 3 does with this

Part 2 stopped at *a package that compiles and can be published*. Part 3 takes
that package into a cluster: the layered model that instantiates it, the
defaults fold in practice, engine blocks (`flux:` / `kluctl:`), and the
uncomfortable part every "declarative everything" article skips — bootstrapping a
cluster before a GitOps controller can exist.

> [!TIP]
> If you want to look at code before reading Part 3, every demo in the
> repository compiles with `cue export` and needs no cluster — run
> `vendir sync` inside it first, because the vendored `cue.mod/pkg` is
> untracked: [`demo/`](https://github.com/epcim/mxc/tree/main/demo).
