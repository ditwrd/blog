---
title: "Crossplane: Managing Cloud Infrastructure With Kubernetes"
date: 2026-07-11
draft: false
description: "Terraform works. But what if your infrastructure could fix itself when it drifts? Here's what I learned migrating from Terragrunt to Crossplane."
tags:
  [
    "Crossplane",
    "DevOps",
    "Cloud",
    "Kubernetes",
    "Platform Engineering",
    "IaC",
    "Learn",
    "Reinventing The Wheel",
  ]
series: ["Crossplane"]
series_order: 1
---

# Overview

 I've been building cloud infrastructure the standard way for years: Terragrunt on top of a Terraform backend, modular HCL, remote state locking. Hundreds of resources orchestrated across environments. But the execution model has a blind spot: you run `terragrunt apply`, the resources come up, and no one watches them until the next drift surfaces in a plan.

 Every team wants their own set of cloud resources an S3 bucket here, a VPC with subnets and NAT gateways there and they want it *their* way. The tooling works, but it's stateless.

 Crossplane entered the picture when Kubernetes adoption crossed from deployment orchestration into infrastructure management. It has been gaining traction in the platform engineering space for its approach to this gap.

## Why?

 Traditional IaC follows an *execution* model: run a plan, apply changes, exit. Crossplane follows a *control plane* model: declare desired state, reconcile continuously. That distinction cascades through the entire architecture, state management, access control, drift correction, and delivery all work differently when the system never stops watching.

 The question isn't whether Terraform provisions resources correctly. It does. The question is what happens between runs.

## Question Chain

> **What's wrong with Terraform?**

Terraform is great at what it does. It has an enormous provider ecosystem, a mature state management system, and it's battle-tested. But its execution model is fundamentally *run-and-forget*: you execute a plan, and until you run it again, no one's watching. Resources get modified out of band (someone adds a tag via the console, an S3 bucket policy drifts), and that difference accumulates silently until your next `plan`.<cite>[^1]</cite>

Terraform is precise about state, it's just not continuous. Crossplane takes the opposite approach: built on the Kubernetes reconciliation loop, it constantly watches resources and corrects drift back to your desired state.<cite>[^1]</cite>

[^1]: [Web](https://docs.crossplane.io/latest/whats-crossplane/) - Crossplane documentation - "What's Crossplane?"

> **What's a "control plane", really?**

The term gets thrown around enough to lose meaning. To put it simply, a control plane is software that manages other software. You tell it what you want, your *desired state*, and it makes it happen, then keeps it that way. The major cloud providers run on this exact pattern: when you call the EC2 API to create an instance, AWS's control plane provisions the VM and reports back. If the instance gets terminated, the control plane detects the drift and acts (or doesn't, depending on how you configured it).

Control planes are a core cloud native pattern.<cite>[^2]</cite> Crossplane generalizes it, letting you build a control plane for *anything*: cloud resources, SaaS APIs, DNS records, even other Kubernetes clusters.

[^2]: [Web](https://docs.crossplane.io/latest/get-started/) - Crossplane documentation - "Get Started"

> **So Crossplane runs inside Kubernetes?**

Exactly. Crossplane is a set of controllers that run inside a Kubernetes cluster. It extends Kubernetes with new custom resources (think of them as CRDs with actual behavior behind them). The neat part: you don't need to write a single line of Go controller code. Crossplane provides the controllers; you describe what you want with YAML (or Python, or Go functions) and it handles the rest.<cite>[^1]</cite>

To extend Kubernetes without Crossplane, you'd typically use Kubebuilder, a lot of boilerplate, reconciliation logic, error handling, and testing for each new resource type. Crossplane removes that entire category of work.

Here's what that looks like architecturally:

{{< mermaid >}}
flowchart TB
    subgraph K8S["Kubernetes Cluster"]
        KAPI["Kubernetes API Server"] --> XCORE["Crossplane Core"]
        XCORE --> PROV["Provider Controller<br/>(e.g. AWS)"]
    end
    USER["kubectl apply"] --> KAPI
    PROV --> CLOUD["Cloud Provider API"]
    CLOUD --> RES["S3 Bucket"]
{{< /mermaid >}}

For me, this clicked when I provisioned an S3 bucket I had managed through Terragrunt for years. The same resource, now reconciling continuously.

> **Okay, but how do I create an S3 bucket with Crossplane?**

You install a Crossplane *provider*, a package that adds support for a set of related managed resources. For example, the AWS S3 provider installs support for all AWS S3 managed resources, including `Bucket`.<cite>[^3]</cite>

Here's what a `Bucket` managed resource looks like:

```yaml
apiVersion: s3.aws.m.upbound.io/v1beta1
kind: Bucket
metadata:
  namespace: default
  generateName: crossplane-bucket-
spec:
  forProvider:
    region: us-east-2
```

You'd create this with `kubectl apply`, and the provider controller takes over: it talks to the AWS API, provisions the bucket, and reports the status back through the custom resource's `status` field. When the `READY` and `SYNCED` columns both show `True`, your bucket is live. Delete the custom resource, and Crossplane deletes the S3 bucket from AWS.<cite>[^3]</cite>

{{< alert "bell" >}}
**Note:** Before you can use providers, you need to configure credentials. Crossplane providers authenticate using Kubernetes Secrets, IRSA (for EKS), or Workload Identity (for GKE). The setup varies per provider, but the pattern is consistent: create a Secret, reference it in a ProviderConfig, and you're set.<cite>[^3]</cite>
{{< /alert >}}

[^3]: [Web](https://docs.crossplane.io/latest/get-started/get-started-with-managed-resources/) - Crossplane documentation - "Get Started With Managed Resources"

> **That's just Terraform in Kubernetes, what's different?**

It's the most common question people have when they first see Crossplane, and it deserves a real answer.

You define your infrastructure declaratively with both tools. The difference is the execution model:

- **Terraform** runs as a CLI or CI pipeline. It resolves your configuration, plans the changes, and applies them. Until the next run, it doesn't know if a resource drifted.
- **Crossplane** runs as a control plane. It continuously watches the state of every managed resource. If someone deletes a bucket through the AWS console, Crossplane recreates it on the next reconciliation loop. If a tag drifts, it's corrected.

This makes Crossplane *GitOps-native* by design. You commit your desired state to Git, ArgoCD or Flux syncs it to the cluster, and Crossplane reconciles from there. No CI pipeline required for provisioning changes. No credential management across multiple runners. No state file to store or lock.<cite>[^4]</cite>

There's another difference worth mentioning: distribution. With Terraform, you publish modules to a registry and pin versions through Git tags. Every project that uses the module has a `source` URL pointing at a specific `ref`. If you forget to bump it, that project stays on the old module version while other teams move forward. Crossplane takes a different approach. Your XRD and Composition are regular Kubernetes resources, installed through `kubectl apply` in the same GitOps pipeline as your applications. The API server IS your registry. Run `kubectl api-resources` and your XRDs list right alongside built-in resource types like Deployments. Access control is RBAC, no separate registry credentials to manage. Providers and functions ship as OCI images, installed once cluster-wide: one installation, every composite resource can use them.

I tested this during my migration. I created an S3 bucket through Crossplane, then deleted it from the AWS console to see what would happen. Crossplane recreated it within seconds.

Here's how the two approaches compare visually:

{{< mermaid >}}
flowchart LR
    subgraph T["Terraform / Terragrunt"]
        TF_PLAN["terraform plan & apply"] --> TF_RES["Resources<br/>created"]
        TF_RES -.->|"drift detected<br/>next run"| TF_PLAN
    end

    subgraph C["Crossplane"]
        CP_APPLY["kubectl apply"] --> CP_WATCH["Provider<br/>reconciles"]
        CP_WATCH -.->|"corrects drift<br/>continuously"| CP_WATCH
    end
{{< /mermaid >}}

[^4]: [Web](https://docs.crossplane.io/latest/guides/crossplane-with-argo-cd/) - Crossplane documentation - "Configuring Crossplane with Argo CD"

> **Alright, but what if my team doesn't want to write S3 Bucket YAML? They want a higher-level "Storage" API.**

This is where Crossplane really shines. The *composition* engine lets you build custom APIs, Crossplane calls them *Composite Resources* (XR), that are backed by a pipeline of *Composition Functions*. You define the schema of your custom resource using a `CompositeResourceDefinition` (XRD), then wire up the composition logic using whatever language you prefer: YAML, Python, KCL, or Go.<cite>[^5]</cite>

Say you want your team to create an `App` that automatically provisions a Deployment, a Service, and an RDS instance. Here's how you'd define the XRD in v2 Crossplane:

```yaml
apiVersion: apiextensions.crossplane.io/v2
kind: CompositeResourceDefinition
metadata:
  name: apps.example.crossplane.io
spec:
  group: example.crossplane.io
  names:
    kind: App
    plural: apps
  scope: Namespaced
  versions:
    - name: v1alpha1
      served: true
      referenceable: true
      schema:
        openAPIV3Schema:
          type: object
          properties:
            spec:
              type: object
              required: [image]
              properties:
                image:
                  type: string
                  description: "The app's OCI container image."
```

Once you've defined the schema and configured a Composition, your team can create apps with a simple custom resource:

```yaml
apiVersion: example.crossplane.io/v1
kind: App
metadata:
  name: my-app
spec:
  image: nginx
```

Behind the scenes, Crossplane renders a Deployment and a Service (and optionally an RDS instance), all without writing a Kubernetes controller.<cite>[^5]</cite>

[^5]: [Web](https://docs.crossplane.io/latest/get-started/get-started-with-composition/) - Crossplane documentation - "Get Started With Composition"

> **Both managed resources and composition? How do they fit together?**

Managed resources give you direct access to individual cloud services: every S3 bucket, RDS instance, or IAM role. Composition builds *on top of* managed resources to create higher-level abstractions. The platform team designs the XRDs and Compositions; the application team just creates the custom resources.

Architecturally:

{{< mermaid >}}
flowchart TB
    subgraph A["App Team creates"]
        APP["kind: App<br/>image: nginx"]
    end
    subgraph P["Platform Team owns"]
        C["Composition function<br/>pipeline"]
    end
    subgraph R["Provider provisions"]
        S3["S3 Bucket"]
        RDS["RDS Instance"]
    end

    APP --> C
    C --> S3
    C --> RDS
{{< /mermaid >}}
This separation is the heart of platform engineering with Crossplane:<cite>[^6]</cite>

- **Platform team** owns the XRDs, Compositions, and provider configurations. They define what "a database" means for the organization.
- **Application team** creates custom resources without caring whether the underlying resource is an RDS instance, a Cloud SQL database, or a managed PostgreSQL on-prem.

This is the model I'm migrating toward. My platform team defines the golden path, and app teams just declare what they need.

[^6]: [Web](https://docs.crossplane.io/latest/composition/) - Crossplane documentation - "Composition"

> **And beyond managed resources and composition, is there more?**

Crossplane v2 introduced a third component: *Operations*. These are function pipelines that run to completion: think certificate monitoring, rolling upgrades, or scheduled maintenance. Unlike managed resources (continuous reconciliation) or composition (resource creation), operations handle tasks that don't fit the typical resource lifecycle pattern. They come in three flavors: `Operation` (run once), `CronOperation` (scheduled), and `WatchOperation` (triggered by resource changes).<cite>[^7]</cite>

There's also the *Package Manager*, which lets you install providers, functions, and even entire control plane configurations, useful for deploying the same setup across multiple clusters or regions.<cite>[^8]</cite>

[^7]: [Web](https://docs.crossplane.io/latest/get-started/get-started-with-operations/) - Crossplane documentation - "Get Started With Operations"
[^8]: [Web](https://docs.crossplane.io/latest/packages/) - Crossplane documentation - "Packages"

## TL;DR

Crossplane is a control plane framework built on Kubernetes that lets you:

- **Provision cloud resources** (S3 buckets, RDS instances, VPCs, etc.) using `kubectl`, with continuous drift correction instead of run-and-forget.
- **Build custom APIs** using Composition, define your own XRDs and wire them to managed resources using Python, YAML, KCL, or Go functions.
- **Run operational tasks** (certificate monitoring, upgrades) through function pipelines.
- **Package and distribute** control plane configurations across multiple environments.

The key difference from traditional IaC tools: Crossplane never stops reconciling. Your desired state is the source of truth, and the control plane corrects any drift automatically.

### Next Up
This was the conceptual overview. In the next post, we'll dive into Crossplane v2 composition: building custom APIs with XRDs, function pipelines, and the patterns that make platform engineering work.

The post after that closes the series with the full platform picture: Backstage as the developer portal, Crossplane as the provisioning engine, and ArgoCD as the GitOps delivery controller.
Have a good day!
