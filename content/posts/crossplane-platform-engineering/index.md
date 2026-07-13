---
title: "Three Tools, One Platform: Backstage, Crossplane, and ArgoCD"
date: 2026-07-13
draft: true
description: "Crossplane gives you infrastructure-as-code with continuous reconciliation. Backstage gives developers a portal to discover and request it. ArgoCD delivers it through GitOps. Here's how the three fit together."
tags: ["Crossplane", "Platform Engineering", "Kubernetes", "ArgoCD", "Backstage", "DevOps", "Cloud", "Learn"]
series: ["Crossplane"]
series_order: 3
---

# Three Tools, One Platform: Backstage, Crossplane, and ArgoCD

> Based on the first two posts in this series: [Crossplane: Managing Infrastructure With Kubernetes](../crossplane) and [Designing Custom Cloud APIs with Crossplane v2 Composition](../crossplane-composition).

The first post covered Crossplane's managed resources and the continuous reconciliation model. The second post showed how composition builds custom APIs on top of them. This one answers the next obvious question: once you have these custom APIs, how do teams actually discover and use them?

If you hand someone a Crossplane claim manifest and say "kubectl apply this", you have not built a platform. You have built a CLI argument.

A real platform needs three things: infrastructure that reconciles itself (Crossplane), a catalog where developers discover and request resources (Backstage), and a delivery pipeline that enforces Git as the source of truth (ArgoCD). None of these tools does all three jobs. Together, they cover the full spectrum from cloud API to developer experience.

## Question Chain

> **What's missing when you only have Crossplane?**

Crossplane is a control plane framework. It gives you custom resource definitions, composition pipelines, and continuous reconciliation. You define your XRDs and Compositions, and teams create claims through `kubectl`. That works. But it puts the cognitive burden on the developer: they need to know which XRDs exist, what fields they accept, where to find examples, and how to format the YAML.

The gaps start showing fast:

* **Discovery.** Run `kubectl get xrd` lists your XRDs, but that is not a catalog. A developer should be able to browse "what databases can I provision?" in a UI, see the schema, and click a button to create one.
* **Self-service.** Writing a YAML file and running `kubectl apply` is not self-service. Self-service means a form with dropdowns, validation, and sensible defaults. It means not touching a terminal.
* **Governance.** How do you control who can provision which resources? Crossplane supports RBAC, but auditing and approval workflows need more.
* **Day-2 operations.** Someone created a claim six months ago and needs to resize it. Where do they find it? How do they update it without re-reading the docs?

These are not Crossplane's problems to solve. Crossplane is the engine. You still need a vehicle around it.

> **So what fills those gaps?**

Three tools, one platform.

**Backstage** is the developer portal. It provides the catalog where all your services, APIs, and infrastructure resources live. It runs the scaffolder, where developers fill in a form and get a pull request with the right YAML. It surfaces TechDocs so the documentation lives next to the resources they describe.

**Crossplane** is the infrastructure engine. It owns the translation from a developer's intent (a `PostgresDatabase` claim) to actual cloud resources (RDS instance, security group, subnet group, random password). It stays running, watching for drift and correcting it.

**ArgoCD** is the GitOps delivery controller. It sits between Backstage and Crossplane, enforcing that whatever is in the Git repository is what runs in the cluster. When Backstage's scaffolder creates a pull request with a new claim, ArgoCD syncs it. When someone deletes a claim from Git, ArgoCD removes it from the cluster and Crossplane tears down the cloud resources.

Each tool has a single responsibility. None of them overlaps, and none of them is optional if you want the full workflow.

> **What does Backstage actually bring to the table?**

Backstage started as Spotify's internal developer portal and was open-sourced through the CNCF. It has three features that matter for this stack.

**The Software Catalog.** Backstage ingests entities from your cluster: deployments, services, and through plugins, your Crossplane claims and XRDs. Every resource gets a page with its spec, status, relationship graph, and linked documentation. Developers search one catalog instead of switching between kubectl and a cloud console.

**The Scaffolder.** This is the self-service interface. Platform engineers define Software Templates that ask for parameters (database name, region, size) and produce Kubernetes manifests. The scaffolder pushes the result as a pull request to a GitOps repository. Developers never write YAML. They fill in a form and click "Create."

**The Plugin Ecosystem.** Backstage has over a hundred plugins. The ones relevant here come from TerraSky, who built an entire suite for Crossplane integration: auto-ingesting XRDs as catalog entities, generating Software Templates from XRD schemas, and visualizing the resource hierarchy from Claim to Managed Resource.<cite>[^1]</cite>

> **And ArgoCD fits where exactly?**

ArgoCD is the GitOps controller. It watches a Git repository and ensures the cluster matches its contents. When a developer uses the Backstage scaffolder to request a new database, the scaffolder creates a pull request with a Crossplane claim manifest. A reviewer approves it. ArgoCD detects the new manifest in the main branch and applies it to the cluster. Crossplane picks it up and provisions the database.

The same flow works in reverse: to decommission the database, delete the manifest from Git. ArgoCD removes the claim from the cluster. Crossplane's deletion protection and dependant cleanup handle the rest.

This GitOps loop is the reason you do not need a separate CI pipeline for infrastructure changes. There is no `terraform apply` step. There is no state file to store or lock. The manifest in Git IS the source of truth, and ArgoCD enforces it.

> **How do they all fit together?**

Here is the architecture:

{{< mermaid >}}
flowchart TB
    DEV["Developer"] --> BS["Backstage<br/>software catalog + scaffolder"]
    BS --> PR["Pull request<br/>to GitOps repo"]
    PR --> ARGO["ArgoCD<br/>syncs to cluster"]
    ARGO --> CLAIM["Crossplane Claim<br/>(e.g. XPostgresDatabase)"]
    CLAIM --> XR["Composite Resource<br/>(XPostgresDatabase)"]
    XR --> MR1["RDS Instance"]
    XR --> MR2["Security Group"]
    XR --> MR3["Subnet Group"]
    CLAIM -.->|"auto-discovered"| BS
{{< /mermaid >}}

The flow starts and ends in Backstage. The developer browses the catalog, finds the "Postgres Database" template, fills in the form. Backstage creates a pull request with the rendered claim manifest. A teammate reviews it, approves it, and merges it. ArgoCD detects the change and applies the manifest to the cluster. Crossplane's Composition pipeline creates the RDS instance, security group, and subnet group. The claim's status updates to Ready, and Backstage discovers it through the Kubernetes ingestor plugin, adding it to the catalog automatically.

The dashed line matters: Backstage does not just push claims and forget. It continuously discovers what exists. The catalog stays in sync because the ingestor plugin watches the cluster, not because someone updated a config file.

> **What does this look like in practice?**

I have been testing this exact stack. The setup runs Backstage with three TerraSky plugins: the kubernetes-ingestor for auto-discovery, the crossplane-resources plugin for the resource graph, and the scaffolder utilities that turn form inputs into claim manifests.<cite>[^2]</cite>

Here is how it works end to end.

The kubernetes-ingestor plugin connects to the cluster and scans for Crossplane resources. It finds every XRD registered in the cluster and creates a Backstage API entity for each one. It also finds every claim (the actual instances of those XRDs) and creates a Backstage Component entity with a dependency link back to the API it implements.

For each XRD, the ingestor detects the OpenAPI schema from `spec.versions[*].schema.openAPIV3Schema` and generates a Software Template for creating new claims. That means when the platform team publishes a new Composition, a Backstage template appears automatically. No manual catalog registration, no separate template definition to maintain. A developer picks the template from the scaffolder, fills in the fields (database name, region, size), and submits it. The scaffolder renders the claim manifest and pushes it to the GitOps repo as a pull request.

Day-2 updates follow a different path. My test project includes an "Update Kubernetes Manifest" template that takes an existing claim from the catalog, fetches its YAML from the GitOps repository, parses it, accepts spec edits through a form, and creates a PR with the changes.<cite>[^3]</cite> The claim's annotation (`terasky.backstage.io/source-file-url`) tells the template where to find the source file in Git, and the scaffolder handles the rest: clone, modify, commit, PR.

The crossplane-resources plugin adds visibility on the Backstage entity detail page. For any claim in the catalog, the plugin shows the dependency graph: claim to composite resource to managed resources. You can see the S3 bucket, the SQS queue, and the queue policy that a single `XNotification` claim created, all in a tree view without leaving Backstage.

> **Is this production-ready or still rough?**

Both. The pattern works. The TerraSky plugins are mature (the crossplane-resources backend is at version 1.15), and the BACK Stack reference architecture shows how to deploy everything together.<cite>[^4]</cite> But the exact implementation depends on your cluster setup, Git provider, and how strictly you enforce the GitOps workflow.

A few things I hit during testing. The auto-generated templates from XRD schemas produce usable forms, but you will want to customize the field labels, descriptions, and validation for your team's conventions. The GitOps manifest updater template uses annotation-based configuration (`terasky.backstage.io/source-file-url`) which works well for greenfield projects but needs manual annotations on existing claims. And the scaffolder's pull request workflow assumes the developer has GitHub credentials configured through Backstage's auth integration, which adds setup overhead.

None of these are blockers. They are the difference between a demo and a production deployment. The foundation is solid: ingestion works, template generation works, the resource graph works, and the pull request flow works.

## TL;DR

Building a real platform with Crossplane means solving three problems: infrastructure provisioning, developer self-service, and GitOps delivery. Three tools, one platform:

* **Crossplane** is the infrastructure engine: XRDs, Compositions, continuous reconciliation.
* **Backstage** is the developer portal: catalog, scaffolder forms, TechDocs, resource visualization.
* **ArgoCD** is the GitOps controller: syncs Git to cluster, enforces desired state, detects drift.

The TerraSky plugins bridge the gap between Backstage and Crossplane: auto-discovering XRDs as catalog entities, generating scaffolder templates from API schemas, and visualizing the claim-to-resource hierarchy. The result is a workflow where the platform team defines the abstractions, developers request resources through a UI, and everything goes through Git.

Every infrastructure change is a pull request. Every resource is in the catalog. Every cloud API call runs through Crossplane's reconciliation loop. That is what platform engineering looks like when the tools stop overlapping and start composing.

### Next Up

This post closes the Crossplane series for now. The three posts cover the conceptual model, the composition engine, and the platform integration layer that makes it all usable. If you are building a platform and wondering where to start, pick the gap that hurts most: infrastructure drift (start with Crossplane), developer experience (start with Backstage), or delivery pipeline (start with ArgoCD). Each tool works independently. They just work better together.

Have a good day!

[^1]: [Web](https://terasky-oss.github.io/backstage-plugins/plugins/crossplane/overview/) - TerraSky Crossplane Backstage plugin documentation
[^2]: [Web](https://github.com/terasky-oss/backstage-plugins) - TerraSky open-source Backstage plugins monorepo (Kubernetes Ingestor, Crossplane Resources, Scaffolder Utils)
[^3]: [Web](https://vrabbi.cloud/post/integrating-backstage-with-crossplane/) - Blog post by a TerraSky plugin author on integrating Backstage with Crossplane
[^4]: [Web](https://backstack.dev/) - BACK Stack reference architecture: Backstage, ArgoCD, Crossplane, Kyverno
