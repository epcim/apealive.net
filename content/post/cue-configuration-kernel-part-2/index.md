---
title: "CUE Configuration Kernel (Part 2/2)"
date: 2026-07-27T14:24:00+02:00
tags: ['cue', 'gitops', 'kubernetes', 'mxc', 'kluctl', 'devops']
draft: true
---

> **Subtitle: Enter MXC, the Declarative CUE-Based GitOps Engine**

---

> "Application configuration will never be unified. Deployment configuration must be."

In the first part of our series, we explored **CUE (Configure, Unify, Execute)** as a modern, type-safe configuration kernel and surveyed 13 powerful design patterns for ingesting, validating, and sizing infrastructure parameters.

> [!NOTE]
> This is Part 2 of our CUE Configuration Kernel series. If you missed Part 1 covering CUE options and validation mathematics, you can check it out here:
> **[CUE Configuration Kernel (Part 1/2)]({{< ref "cue-configuration-kernel-part-1" >}})**

Now, we will focus on **MXC (Model-driven Configuration Unification)**, a revolutionary declarative GitOps engine we designed for our home lab and enterprise infrastructure (`cluster-home-mxc`). Driven by CUE and integrated with **Kluctl** and **Woodpecker CI/CD**, MXC demonstrates how we can move away from text-templating hacks and towards a strongly typed, validated, and model-driven GitOps topology.

---

## The Core Philosophy: Decoupling Intent from Implementation

Applications have incredibly diverse runtime needs. A media server like Emby needs raw hardware GPU acceleration, Home Assistant (`hass`) requires host-path Bluetooth sockets, a database needs specific volume provisioning, and a game namespace needs isolated egress-blocking policies. Trying to force all of these applications to use a single, unified YAML template is an exercise in futility.

Instead, MXC establishes a declarative hierarchy across three separate layers:

```
┌────────────────────────────────────────────────────────┐
│                     CLUSTER LAYER                      │
│            (VIPs, Domains, Storage Classes)            │
│               [ Highest Precedence / Level 1 ]        │
└───────────────────────────┬────────────────────────────┘
                            ▼
┌────────────────────────────────────────────────────────┐
│                      STACK LAYER                       │
│             (Sizing, Workloads, Features)              │
│               [ Medium Precedence / Level 2 ]          │
└───────────────────────────┬────────────────────────────┘
                            ▼
┌────────────────────────────────────────────────────────┐
│                     ADAPTER LAYER                      │
│             (Kluctl, Helm, Raw Manifests)              │
│               [ Primary Output / Level 3 ]             │
└────────────────────────────────────────────────────────┘
```

1. **Cluster Layer (`cluster-home-mxc/`):** Environment-specific operational parameters (VLAN VIPs, ingress domains, persistent storage classes, secrets).
2. **Stack Layer (`mxc/stack/`):** Reusable service compositions (monitoring stacks, media workloads, gateway services). The stack layer defines *sizing, features, and defaults*.
3. **Adapter Layer (`template/kluctl/`):** Simple Jina/Kluctl adapters that convert CUE-validated configuration outputs directly into native Helm charts or Kubernetes resource manifests.

By using **CUE** as our core configuration kernel, we treat our infrastructure as a compile-time codebase. CUE is a constraint-based data validation language that is a superset of JSON. It allows us to merge values, define strict type constraints, and generate fully validated configurations before a single line of YAML is applied to our cluster.

---

## Architectural Inspiration: The K0rdent Influence

When designing the lifecycle and structural layout of the MXC platform, we drew inspiration from cloud-native cluster management systems like **K0rdent**. K0rdent treats infrastructure as distinct service profiles and cluster templates that decouple bare-metal/virtual resource provisioning from service-layer deployments.

In MXC, we model our clusters similarly. A cluster is not defined by raw YAML resource definitions. Instead, a cluster is represented as a single, compiled CUE schema (`#ClusterConfig`) that models cluster network identities, storage providers, and service allocations. This allows us to instantiate an entire cluster profile in a few lines of declarative CUE, which is then projected into our underlying Kluctl deployment paths.

---

## The Rule of Schemas: No Custom Inventions

A key lesson learned during the development of MXC is **schema preservation**. It is tempting to write hand-crafted CUE schemas for every resource. However, custom schemas are a maintenance nightmare and drift away from upstream standards.

In MXC, we enforce a strict rule: **We do not write custom CUE definitions for standard Kubernetes APIs.**

For example, when we designed the traffic isolation policy for our `game` namespace, we imported the official Kubernetes CUE schemas directly from `cue.dev/x/k8s.io/api/networking/v1` and exposed them as `schema.#K8sNetworkPolicy`.

```cue
// mxc/stack/game/policy.cue
package game

import (
    "github.com/epcim/mxc/schema"
)

// Standard, officially typed network policy
gamesIsolationPolicy: schema.#K8sNetworkPolicy & {
    metadata: {
        name:      "games-isolation"
        namespace: "games"
    }
    spec: {
        podSelector: {}
        policyTypes: ["Ingress", "Egress"]
        // ... type-safe rule declarations ...
    }
}
```

This guarantees:
* Standard IDE autocompletion via the YAML language server.
* Upstream compatibility with raw Kubernetes definitions.
* Zero maintenance overhead when Kubernetes updates its API groups.

---

## Conclusion

While the benefits, mathematical guarantees, and long-term maintainability of a model-driven approach are already quite clear to me as the author, every engineering team operates under unique constraints and should ultimately evaluate these paradigms to form their own conclusions.

To round out this discussion, here is a highly concise, AI-generated summary of the core philosophical takeaways:

> [!NOTE]
> ### AI-Generated Summary: The Next Generation of GitOps
>
> By combining the structural constraint power of **CUE** with the dry-run, force-applying validation engine of **Kluctl**, the **MXC project** provides a blueprint for modern infrastructure engineering.
>
> We no longer write templates. We build declarative models of our systems.
>
> When you validate a cluster in MXC, you aren't just testing if a templated YAML block renders; you are compiling a type-safe representation of your entire physical and virtual network topology. If a service requests more memory than its flavor constraints allow, or attempts to reference a database endpoint that doesn't exist, the CUE compiler catches it instantly—long before it ever reaches a real Kubernetes API.
>
> This is model-driven infrastructure. This is GitOps, evolved.
