---
title: "Designing Custom Cloud APIs with Crossplane v2 Composition"
date: 2026-07-12
draft: false
description: "Crossplane v2 composition lets platform teams build custom infrastructure APIs. Here's how to design XRDs, wire function pipelines, and avoid the gotchas."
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
series_order: 2
---

> Based on the first post in this series: [Crossplane: Managing Infrastructure With Kubernetes](../crossplane).

# Designing Custom Cloud APIs with Crossplane v2 Composition

## Why Composition?

The first post in this series covered Crossplane's managed resources: provision an S3 bucket with `kubectl apply`, get continuous reconciliation for free. That's useful, but it's not where Crossplane differentiates from Terraform.

The real power comes when you stop giving teams raw S3 buckets and start giving them *their* API. A `Database` that provisions RDS with a security group, subnet group, and random admin password. A `Network` that creates a VPC, subnets, NAT gateways, and route tables from a single CIDR input.

Crossplane calls this *composition*. You define the schema of your custom resource, then wire up a pipeline that decides what managed resources to create when someone uses it.<cite>[^1]</cite>

Your application team writes three lines of YAML and gets a fully wired cloud resource. They don't know about `QueuePolicy` or `BucketNotification`. They don't need to.

## The Three Parts

A composition has three pieces:

- **CompositeResourceDefinition (XRD)** — the schema. What fields does your custom resource have? Which are required?
- **Composition** — the template. What managed resources does Crossplane create when someone applies the custom resource?
- **Composed resources** — the managed resources the pipeline creates (S3 buckets, SQS queues, RDS instances, whatever).

In Crossplane v2, the XRD uses `apiextensions.crossplane.io/v2`, and the Composition stays at `apiextensions.crossplane.io/v1` (there is no v2 Composition API). The pipeline approach replaced the old patch-and-transform `mode: Resources`, which is gone in v2.<cite>[^2]</cite>

## A Concrete Example: XNotification

Say you want a pattern where app teams create an event notification channel: when files land in an S3 bucket, the system sends a notification to a queue. The app team should just declare their intent. No SQS policy hand-editing, no IAM setup.

Here's the XR an app team creates:

```yaml
apiVersion: storage.example.org/v1alpha1
kind: XNotification
metadata:
  name: image-uploads
spec:
  region: us-east-2
  bucketName: my-app-image-uploads
```

Under the hood, Crossplane provisions three resources: an S3 bucket, an SQS queue, and a queue policy that lets S3 send messages to the queue.

### The XRD

The XRD defines the schema. `region` and `bucketName` are required. Everything else is optional with sensible defaults:

```yaml
apiVersion: apiextensions.crossplane.io/v2
kind: CompositeResourceDefinition
metadata:
  name: xnotifications.storage.example.org
spec:
  group: storage.example.org
  names:
    kind: XNotification
    plural: xnotifications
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
              required:
                - region
                - bucketName
              properties:
                region:
                  type: string
                  description: "AWS region"
                bucketName:
                  type: string
                  description: "Name of the S3 bucket"
```

Every v2 XRD must use `apiextensions.crossplane.io/v2`, set `scope: Namespaced` (or `Cluster`), and include at least one version. The old `claimNames` and `connectionSecretKeys` fields are v1-only and rejected by v2.<cite>[^3]</cite>

The `versions` array controls which API versions your XRD serves. `served: true` tells the Kubernetes API server to accept requests for this version. `referenceable: true` makes it the internal storage version, resources are converted to this format before being written to etcd. Only one version can be `referenceable: true` at a time, and at least one version must have both flags set to true.

### The Composition

The Composition tells Crossplane what to do when someone creates an `XNotification`. It uses a pipeline of *composition functions* — Crossplane extensions that template resources.

The standard pipeline has two steps: render the managed resources with `function-go-templating`, then let `function-auto-ready` mark the XR as ready when all resources are healthy.<cite>[^4]</cite>

```yaml
apiVersion: apiextensions.crossplane.io/v1
kind: Composition
metadata:
  name: xnotifications.storage.example.org-v1alpha1
spec:
  compositeTypeRef:
    apiVersion: storage.example.org/v1alpha1
    kind: XNotification
  mode: Pipeline
  pipeline:
    - step: render
      functionRef:
        name: function-go-templating
      input:
        apiVersion: gotemplating.fn.crossplane.io/v1beta1
        kind: GoTemplate
        source: Inline
        inline:
          template: |
            ---
            apiVersion: s3.aws.m.upbound.io/v1beta1
            kind: Bucket
            metadata:
              annotations:
                {{ setResourceNameAnnotation "bucket" }}
            spec:
              forProvider:
                region: {{ .observed.composite.resource.spec.region }}
              providerConfigRef:
                name: default
                kind: ClusterProviderConfig
            ---
            apiVersion: sqs.aws.m.upbound.io/v1beta1
            kind: Queue
            metadata:
              annotations:
                {{ setResourceNameAnnotation "queue" }}
            spec:
              forProvider:
                region: {{ .observed.composite.resource.spec.region }}
              writeConnectionSecretToRef:
                name: {{ .observed.composite.resource.metadata.name }}-queue-conn
              providerConfigRef:
                name: default
                kind: ClusterProviderConfig
            ---
            {{ $obs := default (dict) $.observed.resources }}
            {{ $data := dig "queue" (dict) $obs }}
            {{ $arn := dig "resource" "status" "atProvider" "arn" "" $data }}
            apiVersion: sqs.aws.m.upbound.io/v1beta1
            kind: QueuePolicy
            metadata:
              annotations:
                {{ setResourceNameAnnotation "queue-policy" }}
            spec:
              forProvider:
                region: {{ .observed.composite.resource.spec.region }}
                queueUrlRef:
                  name: {{ .observed.composite.resource.metadata.name }}-queue
                policy: |
                  {
                    "Version": "2012-10-17",
                    "Statement": [
                      {
                        "Effect": "Allow",
                        "Principal": { "Service": "s3.amazonaws.com" },
                        "Action": "sqs:SendMessage",
                        "Resource": "{{ $arn }}"
                      }
                    ]
                  }
              providerConfigRef:
                name: default
                kind: ClusterProviderConfig
    - step: ready
      functionRef:
        name: function-auto-ready
```

Three things happen here:

1. **Bucket** — created with the region from the XR. No dependencies.
2. **Queue** — created with `writeConnectionSecretToRef` so connection details (URL, ARN) are automatically published to a Kubernetes Secret.
3. **QueuePolicy** — references the queue via `queueUrlRef`, and reads the queue's ARN from Crossplane's observed state to build the IAM policy document.

The `queueUrlRef` creates an ordering dependency: Crossplane waits for the Queue before creating the QueuePolicy. The ARN read from `$.observed.resources` uses a nil-guard pattern (`default (dict) ...`) because on the first reconcile pass, `observed.resources` is empty and `dig` (unlike `index`) handles missing keys safely.

### The Data Flow

Here's how the pipeline processes an XR:

{{< mermaid >}}
flowchart TB
    APPLY["kubectl apply<br/>XNotification"] --> API["Kubernetes API Server"]
    API --> CP["Crossplane<br/>reconciler"]
    CP --> PL["Composition<br/>pipeline"]
    PL --> GT["function-go-templating<br/>renders resources"]
    GT --> FR["function-auto-ready<br/>checks readiness"]
    FR --> MR1["S3 Bucket"]
    FR --> MR2["SQS Queue"]
    FR --> MR3["QueuePolicy"]
    MR2 -.->|ARN<br/>from observed| MR3
{{< /mermaid >}}

Crossplane calls `function-go-templating` with the current XR state. The function returns the three managed resources. Crossplane then calls `function-auto-ready`, which monitors each resource's `Ready` condition. When all three are healthy, it marks the XR as `Ready: True`.

If someone deletes the bucket through the AWS console, Crossplane's reconciler detects the drift on the next loop and recreates it. The XR stays `Ready: False` until the bucket comes back.

## What Burns You First

Composition is powerful, but the pipeline has edges that will trip you up on your first few attempts. These are the ones I hit:

### 1. The trim-collapse bug

Go templates use `{{-` (left trim) to eat whitespace before a directive. If you put `{{- range }}` on its own line between a YAML key and its list value, it eats the newline separating them. The YAML decoder sees:

```yaml
queue: - id: foo
```

instead of:

```yaml
queue:
  - id: foo
```

The error message points at the *parent key* (`queue`), not your template directive. The fix: drop the left trim. Use `{{ range }}` (no dash) on its own line. The blank line between the key and the first item is valid YAML.<cite>[^5]</cite>

### 2. `observed.resources` is nil on first reconcile

The first time Crossplane evaluates your composition, no resources exist yet. `$.observed.resources` is an empty dict (or nil for older function versions). Accessing a key with Go's `index` panics. Use `dig` from Sprig instead:

```yaml
{{ $obs := default (dict) $.observed.resources }}
{{ $data := dig "queue" (dict) $obs }}
{{ $arn := dig "resource" "status" "atProvider" "arn" "" $data }}
```

Each line is safe at every level. If the queue hasn't been created yet, `$arn` is an empty string and the policy document still renders — it just won't include a real ARN until the next reconcile pass.

### 3. `providerConfigRef` must include `kind`

Crossplane providers need a `providerConfigRef` on every managed resource. Omitting `kind` fails with `spec.providerConfigRef.kind: Required value`. The standard setup uses:

```yaml
providerConfigRef:
  name: default
  kind: ClusterProviderConfig
```

Use `ClusterProviderConfig` (cluster-scoped) unless you need namespace-scoped `ProviderConfig` for multi-tenant isolation.

### 4. `setResourceNameAnnotation` is required

Every composed resource needs `{{ setResourceNameAnnotation "key" }}` in its metadata annotations. Without it, Crossplane treats the resource as a status update on the XR and never creates it.

### 5. Never set `crossplane.io/external-name`

The provider manages the external name automatically. Setting it in your template causes a perpetual diff on every reconcile: Crossplane writes it, the provider overwrites it, the next loop detects drift. Your generation counter climbs and the circuit breaker eventually trips.

## The Composition Function Ecosystem

The example uses `function-go-templating` because Go templates are familiar to anyone who has written a Helm chart. But Crossplane v2 supports half a dozen composition functions, each suited to different patterns. They all package as OCI images, install the same way, and plug into the same pipeline.

### Declarative: Patch and Transform

`function-patch-and-transform` ported the v1.x patch-and-transform mode to a function. You define YAML resource templates with static field patches from the XR. No conditionals, no loops. Good for small, stable compositions where you just need to copy a few fields.

### Templated: Go Templating

`function-go-templating` uses Go templates with the Sprig function library. Full control flow with `if`, `range`, and `with`. Best when you need conditionals, iteration over arrays, or the nil-guard patterns covered in the gotchas above. The tradeoff is verbose syntax and cryptic error messages.

### Programmatic: KCL and Python

`function-python` uses the full Python standard library inside your composition. `function-kcl` uses KCL, a sandboxed DSL from KusionStack. Both handle complex data transformation and conditional resource creation. If you would reach for a `for` loop or a `locals` block in Terraform, reach for a programmatic function here.

### YAML + CEL: Kro

`function-kro` (Kubernetes Resource Orchestrator) takes a different approach: define resources in YAML, wire them with CEL expressions, and let the function resolve dependencies automatically. No templates, no code files. CEL strikes a balance between YAML simplicity and the expressiveness of a full language.[^7]

### Single-Purpose Utilities

Several functions handle one job well:
- `function-auto-ready` checks composed resource conditions and marks the XR ready (already in the pipeline above).
- `function-extra-resources` fetches cluster-scoped resources into the pipeline context.
- `function-environment-configs` injects environment-specific overrides.
- `function-cidr` computes CIDR subnet ranges.

### Custom Functions

If none of the published options fit, write your own. Crossplane provides a Go SDK (`function-sdk`) that implements the gRPC composition function protocol. Package your function as an OCI image and install it with `kubectl apply`, same as any other function. The pipeline treats it identically to a published one.

## Why the Pipeline Architecture Matters

The pipeline is more than a glorified template renderer. Because each step passes its output to the next, you can mix functions in a single pipeline: render with `function-go-templating` in step one, inject environment configs with `function-environment-configs` in step two, then check readiness with `function-auto-ready` in step three. Each function does one job, and the pipeline composes them.

This also means you can test each step independently. Crossplane provides a `crossplane render` command that runs your composition pipeline locally against a mock XR, no cluster needed:

```bash
crossplane render xr.yaml composition.yaml functions.yaml \
  --crossplane-version=v2.3.1
```

The version pin is important: without it, the default CLI version rejects v2 XRD schemas. This workflow lets you iterate on template syntax, test the nil-guard patterns, and verify the rendered output before committing.

## API Versioning

Your XRD will evolve. You will add a field, rename a property, or realize `spec.engine` should be an enum. Crossplane supports multiple API versions in a single XRD, so you can make breaking changes without disrupting existing resources.

**Schema evolution rules.** Additive changes (new optional fields, new enum values) are safe within a version. Removals, renames, type changes, and new required fields need a new version.

### Adding a Version

Extend the `versions` array with the new schema, keeping the old version served:

```yaml
versions:
  - name: v1beta1
    served: true
    referenceable: true
    schema:
      openAPIV3Schema:
        type: object
        properties:
          spec:
            type: object
            required: [region, bucketName]
            properties:
              region:
                type: string
              bucketName:
                type: string
              notificationEvents:
                type: array
                items:
                  type: string
  - name: v1alpha1
    served: true
    referenceable: false
    schema:
      # ... unchanged from before
```

This adds `v1beta1` with an optional `notificationEvents` field. `v1alpha1` stays served but is no longer the storage version. Crossplane converts all stored resources to `v1beta1` internally.

### What This Means for Your Composition

Your Composition pins to a specific XRD version through `compositeTypeRef`:

```yaml
compositeTypeRef:
  apiVersion: storage.example.org/v1alpha1
  kind: XNotification
```

To use new features, create a second Composition targeting `storage.example.org/v1beta1`. Both coexist: old resources stay on `v1alpha1`, new ones use `v1beta1`. Migrate consumers one at a time.

### Composition Revisions

Every Composition change creates a `CompositionRevision`, an immutable snapshot with an incrementing revision number. By default, XRs auto-update to the latest revision.<cite>[^6]</cite> For canary rollouts or rollback, set `compositionUpdatePolicy: Manual`:

```yaml
spec:
  crossplane:
    compositionUpdatePolicy: Manual
    compositionRevisionRef:
      name: xnotifications-v1alpha1-abc123
```

This pins the XR to a specific revision. When you are ready to roll forward, update the `compositionRevisionRef` name. No redeploy needed.

### Deprecation Flow

Once all consumers have migrated to the new version:

```yaml
versions:
  - name: v1beta1
    served: true
    referenceable: true
  - name: v1alpha1
    served: false
    referenceable: false
    deprecated: true
    deprecationWarning: "v1alpha1 is deprecated. Migrate to v1beta1."
```

Setting `served: false` removes the old version from the API. Clients must update their manifest's `apiVersion` to the new version. The `deprecationWarning` appears in API responses for anyone still using the old version. Once no resources reference it, remove it entirely from the `versions` array.

Crossplane's conversion webhook handles internal storage between versions automatically: resources written as `v1alpha1` are stored as `v1beta1` and served back in whichever version the client requests.<cite>[^3]</cite> Field renames or type changes between version schemas are lossy though: if you renamed `bucketName` to `name` in the new schema, clients reading the old schema would not find their field. Plan schema changes carefully.

## Designing for Your Platform

When you design XRDs for your organization, a few principles make the difference between an API your team adopts and one they ignore.

**Required fields sparingly.** Once a field is required in a published version, you cannot remove it. Prefer optional with a `default`. For example, `region` should default to your primary region, not be required from every team.

**Prefer enums over booleans.** `spec.engine: "postgresql" | "mysql"` lets you add values later without a new API version. `spec.enableBackups: true` locks you in. Booleans are fine for debug toggles; avoid them for anything that might grow.

**Prefer arrays over scalars.** If `spec.widget: "foo"` might become `spec.widgets: ["foo", "bar"]`, start with the array. A single-element array is fine; a breaking version bump is expensive.

**Leave room for variants.** If you might support MySQL and PostgreSQL under one XR, put engine-specific fields in nested objects toggled by a top-level `spec.engine` enum. A flat schema forces you to add top-level fields per engine, which gets messy fast.

## TL;DR

Crossplane v2 composition lets you build custom cloud APIs that abstract away provider complexity:

- **CompositeResourceDefinition (XRD)** defines the schema of your custom API.
- **Composition** uses a function pipeline to template managed resources.
- **Function ecosystem:** six function categories including declarative YAML, Go templates, Python, KCL, YAML+CEL, and custom functions through the SDK. All plug into the same pipeline.
- **Key gotchas:** trim-collapse bug (`{{-` eats YAML newlines), nil `observed.resources` on first reconcile (use `dig`), missing `kind` on `providerConfigRef`, and required `setResourceNameAnnotation`.
- **Test locally** with `crossplane render --crossplane-version=v2.3.1` before committing.
- **Design XRDs** for evolution: required fields sparingly, enums over booleans, arrays over scalars.

### Next Up

Post 1 covered the "what" and post 2 the "how" of custom APIs. The third post in this series takes the next step: Backstage as the developer portal, Crossplane as the provisioning engine, and ArgoCD as the GitOps delivery controller. Three tools, one platform.
Have a good day!

[^1]: [Web](https://docs.crossplane.io/latest/composition/) - Crossplane documentation - "Composition"
[^2]: [Web](https://docs.crossplane.io/latest/get-started/get-started-with-composition/) - Crossplane documentation - "Get Started With Composition"
[^3]: [Web](https://docs.crossplane.io/latest/composition/composite-resource-definitions/) - Crossplane documentation - "Composite Resource Definitions"
[^4]: [Web](https://docs.crossplane.io/latest/composition/compositions/) - Crossplane documentation - "Compositions"
[^5]: [Web](https://github.com/crossplane-contrib/function-go-templating) - function-go-templating GitHub repository
[^6]: [Web](https://docs.crossplane.io/latest/composition/composition-revisions/) - Crossplane documentation - "Composition Revisions"
[^7]: [Web](https://docs.crossplane.io/latest/packages/functions/) - Crossplane documentation - "Functions"
