---
title: "CUE Configuration Kernel (Part 3/3): A Cluster Setup in Practice"
date: 2026-11-17T10:00:00+01:00
tags: ['cue', 'gitops', 'kubernetes', 'mxc', 'kluctl', 'devops']
draft: false
---

> **Subtitle: Layers, engines, and the bootstrap nobody blogs about**

---

> "Application configuration will never be unified. Deployment configuration must be."

[Part 1]({{< ref "cue-configuration-kernel-part-1" >}}) covered the kernel.
[Part 2]({{< ref "cue-configuration-kernel-part-2" >}}) covered the unit you
ship — an application package with defaults, flavors, tests and a version. This
part is the other half: what a cluster looks like when those packages are wired
into it, and what has to happen *before* GitOps can start.

The model, engines and defaults fold compile from the demos in
[`github.com/epcim/mxc`](https://github.com/epcim/mxc) — no cluster required. The
Cilium/barrier bootstrap below is the cluster-repository pattern, not a demo.

---

## Three layers, and which one wins

Applications have incompatible runtime needs. A media server wants a GPU, an
appliance controller wants a host socket, a database wants a volume with a
particular durability class, a game namespace wants its egress blocked. A single
"unified" template for all of them is an exercise in futility — that is the
premise of the whole series.

What *can* be unified is the deployment description. MXC does it in three
layers:

```
┌────────────────────────────────────────────────────────┐
│  CLUSTER LAYER                                         │
│  storage classes, ingress/zone classes, network,       │
│  runtime facts of THIS place                           │
│                              [ declared once per place ]│
└───────────────────────────┬────────────────────────────┘
                            ▼
┌────────────────────────────────────────────────────────┐
│  PACKAGE LAYER                                         │
│  contract, defaults, flavors, tests                    │
│                              [ versioned, shareable ]  │
└───────────────────────────┬────────────────────────────┘
                            ▼
┌────────────────────────────────────────────────────────┐
│  ENGINE LAYER                                          │
│  flux / kluctl / other adapters                        │
│                              [ one owner per object ]  │
└────────────────────────────────────────────────────────┘
```

Read it as a direction of authority, not a stack of abstractions: the cluster
supplies facts, the package supplies knowhow, the engine supplies execution. A
package must never need to know which cluster it lands on — the moment it does,
it has stopped being shareable.

---

## The defaults fold

A cluster is not a pile of overrides; it is a small number of *facts* that every
app inherits unless it says otherwise. Those facts arrive as `defaults` blocks at
several levels and are folded once, per key, innermost wins:

| Level | Declares |
| --- | --- |
| Root | `env.TZ`, `env.GLOBAL_TIER`, `k8s.distribution`, `k8s.storage.defaultClass`, `k8s.storage.classes` |
| Site | overrides `env.GLOBAL_TIER`; adds `k8s.storage.classes.fast` |
| Cluster | `env.CLUSTER_SEAT`, `k8s.storage.defaultClass`, `k8s.ingress` |

```cue
adapters: (_flux.#Bind & {
	cluster:   _cluster
	inherited: [rootDefaults, siteDefaults]
}).adapters
```

The fold is handed to the projection as *plain data* — no template rendering, no
"which values.yaml wins" archaeology. `env.TZ` comes from the root,
`env.GLOBAL_TIER` from the site (it wins over the root), `env.CLUSTER_SEAT` from
the cluster. Runnable demo:
[`demo/defaults-fold`](https://github.com/epcim/mxc/blob/main/demo/defaults-fold/README.md),
which prints both the folded defaults and the projected apps so the merge order
is visible rather than asserted.

Why a fold and not inheritance? Because the result must be *inspectable*. You
can export the folded tree and read it; you cannot read a chain of template
includes.

---

## Instantiating packages

Instances stay thin — Part 2 showed the five-line override. The cluster layer
adds only the **facts of a place**: a hostname, a zone class, a storage class, an
existing claim, a provider binding, an endpoint.

**Facts stay with the place.** Those are properties of a location, not of an
application. A package that fixes such a value is still usable — the `homarr`
stack fixes `namespace: "home"` — but it is usable *where that value is true*.
Package-level facts are overridable defaults, not portable truth.

**Identity must be concrete.** `appName`, namespace and release name have to
resolve to a value before projection, because the output trees are keyed by them.
Part 2 covers the failure ("unresolved disjunction") and why it is worth
knowing before you hit it.

Layout is a real choice, and the repository documents both answers with numbers:
one file per category vs one flat file, same rendered output, measured compile
cost — [`demo/cluster-pkgsplit`](https://github.com/epcim/mxc/blob/main/demo/cluster-pkgsplit/README.md).

---

## The engine is a block, not a fork

An app declares which plane consumes it:

```cue
podinfo: mxc.#App & {
	appName: "podinfo"
	kustomize: namespace: "kluctl-demo"

	kluctl: helmChart: {
		repo: "https://stefanprodan.github.io/podinfo"
		chartName: "podinfo"
		chartVersion: "6.7.1"
		releaseName: "podinfo"
		namespace: "kluctl-demo"
	}
	flux: {
		helmChart: {
			repo: "https://stefanprodan.github.io/podinfo"
			chartName: "podinfo"
			chartVersion: "6.7.1"
			releaseName: "podinfo"
			namespace: "kluctl-demo"
		}
		helmRelease: {
			interval: "15m"
			upgrade: cleanupOnFail: true
		}
	}
	values: replicas: 1
}
```

```bash
just mxc::export -d <cluster> --adapters flux,kluctl
```

A chart-less app is an empty block — `kluctl: {}` declares the plane and nothing
more, and the payload is a kustomization instead of a chart:

```cue
"network-policies": mxc.#App & {
	appName: "network-policies"
	kluctl: {}
	kustomize: {
		namespace: "kluctl-demo"
		overlays: [{
			apiVersion: "networking.k8s.io/v1"
			kind:       "NetworkPolicy"
			metadata: name: "default-deny-ingress", namespace: "kluctl-demo"
			spec: podSelector: {}, policyTypes: ["Ingress"]
		}]
	}
}
```

The two blocks above are also the warning label. Both planes on one app means
both outputs claim the same release; apply them to one cluster and
helm-controller answers `conflict with "helm-controller"` and stops reconciling.
One engine owns an object at runtime — no exceptions, no "just this once".
The demo keeps the shape visible on purpose:
[`demo/cluster-kluctl`](https://github.com/epcim/mxc/blob/main/demo/cluster-kluctl/README.md).

Why keep the abstraction instead of picking an engine once? Because the engine is
the component most likely to change under you, and swapping it should not
rewrite the application definitions. The trade-off, with measurements, is in
[`docs/engine-comparison.md`](https://github.com/epcim/mxc/blob/main/docs/engine-comparison.md).

---

## Bootstrap, then steady state

This is the part most "declarative everything" writing skips, and it is the part
that hurts at 3 AM.

A cluster cannot deploy itself with a GitOps controller before it has a network,
its CRDs, and the controller. Flux is a set of pods; pods need a CNI. A
Kustomization that carries both a custom resource *and* the operator shipping its
CRD fails closed and applies nothing. So a real cluster is built in two stages
with two different tools:

```
  STAGE 1 — BOOTSTRAP (imperative, no Git)
  ├─ CNI (Cilium) chart + policies ......... barrier: CRD served first
  ├─ base namespaces, secrets (SOPS)
  ├─ operator CRDs / install half
  └─ Flux core, synced against a Git revision
                    │
                    │  boundary: flux-system reports Ready True
                    ▼
  STAGE 2 — STEADY STATE (declarative, Git only)
  ├─ every other object
  ├─ every later change
  └─ CLI path is recovery only
```

MXC models the handover instead of hiding it. Apps whose CRDs are consumed by
other apps in the same render get an install stage: the install half goes to a
bootstrap output tree, the root Kustomization `dependsOn` it, and Flux owns the
release from then on. The other classic race — a CR reaching the API server
before its CRD is served — is handled by chart-first ordering plus
`barrier: true` on the policy entry. Order in a list is not a guarantee; a
barrier is.

The boundary is *observable*: stage 1 ends when `flux-system` reports
`Ready True` against a Git revision. Before that, a commit changes nothing. After
it, the CLI is recovery, not the normal path. That single sentence saves more
debugging time than any diagram.

The four verbs — export, build, diff, run — are described in
[usage & 4-stage lifecycle](https://github.com/epcim/mxc/blob/main/README.md#%EF%B8%8F-usage-instructions--4-stage-lifecycle);
ownership is decided in
[engine selection](https://github.com/epcim/mxc/blob/main/README.md#-engine-selection-one-block-per-engine).

---

## Packages come from people who run them

One more direction deserves its own paragraph, because it reverses a habit:
[`epcim/mxc-library`](https://github.com/epcim/mxc-library), today a small
collection of stack packages, is going to be **republished from the author's own
cluster's `mxc.app`** — the packages that cluster actually instantiates and runs.

Not a curated "shared stack of applications that should fit everybody". That
model has been tried and it keeps failing the same way: defaults written for an
imaginary average satisfy nobody, and the curated stack drifts away from what any
real deployment needs. The packages worth sharing are the ones that exist
*because* a deployment demanded them — ports, probes, persistence shapes and
failure modes measured on a real cluster, not guessed in a catalogue.

So the library becomes a place to publish **your** packages, peer-to-peer: fork a
package that already works somewhere, take it as an OCI version, or lift your
own deployment into a package and let the next person override the two facts
that differ. Nothing central has to approve a default. The proof that a package
is right is that somebody is running it.

---

## Where this goes next

Two directions are visible in the repository, neither finished:

- **Topology-aware models.** `#Topology` → `#Location` → `#Cluster` describes
  *your* machines, not a vendor's, and binds the same package per cluster with
  different facts. The
  [`demo/topology-multicloud`](https://github.com/epcim/mxc/tree/main/demo/topology-multicloud/)
  sketch is a sketch — an outlook, not a tutorial.
- **More engines.** Flux and Kluctl are the enabled planes; timoni is a push-plane
  PoC that already emits output (`module/adapters/timoni/`, the timoni fixture in
  `demo/cluster-flux`). ArgoCD is explicitly NOT IMPLEMENTED; helm/kustomize
  shapes are not presented here as working.

And the limits, stated as plainly as the README states them: MXC is not a
configuration management system, it replaces nothing, and it is an open-ended
project built while it is being used. No foundation, no dated roadmap, no
funding model. What it has is a testable claim: **if deployment configuration is
a compiled artifact, then an application is a package you can version, test,
publish — and then place on any cluster without rewriting it.**

---

## Try it

```bash
git clone https://github.com/epcim/mxc
cd mxc/demo/cluster-flux
vendir sync                     # cue.mod/pkg is untracked; fetch it first
cue vet -c=false .
cue export . -e adapters.flux.output.apps --out yaml | head -40
```

| What | Where |
| --- | --- |
| Packages, not a catalog | [Who publishes what](https://github.com/epcim/mxc#-who-publishes-what-packages-not-a-central-catalog) |
| Defaults and sizing | [Flavors & self-unifying merges](https://github.com/epcim/mxc#-scoped-sizing-flavors--self-unifying-merges) |
| Engines | [Multi-engine adapters](https://github.com/epcim/mxc#-multi-engine-adapters--lifecycle-pipeline) |
| Engine trade-offs | [`docs/engine-comparison.md`](https://github.com/epcim/mxc/blob/main/docs/engine-comparison.md) |
| A worked app | [`demo/cluster-flux`](https://github.com/epcim/mxc/tree/main/demo/cluster-flux) |
| Layout trade-offs | [`demo/cluster-pkgsplit`](https://github.com/epcim/mxc/tree/main/demo/cluster-pkgsplit) |
| The bootstrap warning | [`demo/cluster-kluctl`](https://github.com/epcim/mxc/tree/main/demo/cluster-kluctl) |

> [!TIP]
> Start from a demo, not from the specification. After `vendir sync`, every demo
> compiles with `cue export` and none of them needs a cluster — which is exactly
> the property that makes the model worth having.
