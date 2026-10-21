---
title: "What If Terraform Never Exited?"
date: 2026-10-21
draft: false
description: "Terraform applies your code and exits. From my KCD 2026 talk: what changes when a Kubernetes control loop watches your cloud, with Crossplane custom APIs and a pull request for every change."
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
series_order: 3
---



> Based on the first two posts in this series: [Crossplane Is Not Terraform in Kubernetes](../crossplane) and [the follow-up on pipelines](../crossplane-composition).

> At KCD Indonesia 2026 I gave a talk called From Terraform to Crossplane. This post is the whole story of the talk.
> The short version: Terraform runs and forgets, Crossplane never stops watching.
> The first post in this series made that point, so I will not argue it again here.
> I wrote it for people who run Terraform and Kubernetes every day and want to see what changes when the cloud joins the cluster.

## What Terraform does, and what it does not

> **What does Terraform actually do when you run apply?**

It reads the real world, changes it to match your code, writes a state file, and exits.
The state file is where Terraform records what it created.
A line from the Crossplane blog has stuck with me: Terraform is a command-line tool, an interface to control planes.<cite>[^1]</cite>
A control plane is software that keeps a system at the state you declare.
When the run ends, the process is gone, and nothing keeps watching.

<figure>
  <img class="dark:hidden" src="img/01-runs-and-forgets-light.png" alt="Terraform apply ends in done, and then nobody is watching the bucket.">
  <img class="hidden dark:block" src="img/01-runs-and-forgets.png" alt="Terraform apply ends in done, and then nobody is watching the bucket.">
  <figcaption>Terraform runs once and leaves. Nobody watches the bucket afterwards.</figcaption>
</figure>

> **Why is exiting a problem?**

Drift is the state where the real world no longer matches the code.
Nobody watches after the process is gone, so drift stays invisible until the next plan.
Terraform relies on one monolithic state file, and it must hold a lock on that file while a run applies.<cite>[^1]</cite>
Say someone edits that bucket by hand tomorrow.
Terraform finds out only when a person or a pipeline runs plan again.

The rest of this post is the road from that exit to a loop that never stops.

[^1]: [Web](https://blog.crossplane.io/crossplane-vs-terraform/) - Nic Cope - "Crossplane vs Terraform"

## The loop that Kubernetes runs for you

> **So what is a control loop, in plain words?**

Kubernetes is a control plane.
It runs a control loop: read the state you asked for, compare it with the real state, and act to close the gap, forever.
A thermostat works the same way.
You set 21 degrees.
The room sits at 25.
The number you set is the desired state, and the room temperature is the current state.<cite>[^2]</cite>
The thermostat acts to bring the room closer to the number you set.<cite>[^2]</cite>
It never stops asking.
Change the number, and the room follows it back.
It cools, checks, and cools again.
The docs call this "a non-terminating loop that regulates the state of a system".<cite>[^2]</cite>
The docs say the loops "watch the state of your cluster, then make or request changes where needed".<cite>[^2]</cite>
Each loop tries to move the real cluster closer to the state you asked for.<cite>[^2]</cite>
A machine keeps asking, so you do not have to.
A sunny day, a crowd of people, an open window.
The loop does not care why the room got warm.
It sees a difference and closes it.

<figure>
  <img class="dark:hidden" src="img/02-control-loop-light.png" alt="A loop of three steps, observe, compare, act, turning around a check of desired against actual.">
  <img class="hidden dark:block" src="img/02-control-loop.png" alt="A loop of three steps, observe, compare, act, turning around a check of desired against actual.">
  <figcaption>The Kubernetes control loop works like a thermostat and never stops.</figcaption>
</figure>

[^2]: [Web](https://kubernetes.io/docs/concepts/architecture/controller/) - Kubernetes documentation - "Controller"

> **Where does Kubernetes write down what I want and what I have?**

In objects.
Every object has two halves.
Kubernetes calls each object a "record of intent".<cite>[^3]</cite>
The spec is the part of an object where you write what you want.
The status is the part where the cluster reports what it sees.<cite>[^3]</cite>
You write the first.
The system updates the second.<cite>[^3]</cite>
The gap between them is the to-do list of the controller.
A controller is a control loop inside Kubernetes that watches one kind of object.<cite>[^2]</cite>
A loop for pods, a loop for nodes, and one for each kind the cluster knows.<cite>[^2]</cite>
The control plane "continually and actively manages every object's actual state to match the desired state you supplied".<cite>[^3]</cite>
A spec can ask for three replicas of a pod.
The status reports two.
The loop creates the third.
That is why a deleted pod comes back with no command from you.
When the two halves match, the list is empty, and the loop goes back to watching.

<figure>
  <img class="dark:hidden" src="img/03-spec-vs-status-light.png" alt="A spec panel with replicas set to 3 next to a status panel reporting 2 of 3 pods up.">
  <img class="hidden dark:block" src="img/03-spec-vs-status.png" alt="A spec panel with replicas set to 3 next to a status panel reporting 2 of 3 pods up.">
  <figcaption>You write spec. The cluster fills in status. The gap is the work.</figcaption>
</figure>

[^3]: [Web](https://kubernetes.io/docs/concepts/overview/working-with-objects/) - Kubernetes documentation - "Working with Kubernetes Objects"

> **Does a controller have to manage pods?**

No.
The Kubernetes docs describe controllers that read desired state from the API server and then talk directly to an external system.<cite>[^2]</cite>
Nothing in that wording limits the external system to pods, so it can be an S3 bucket.
You do not log into a bucket.
You call its API.
A program can make that call around the clock.
The intent lives in the cluster, and a controller calls the cloud API for you.
Same loop, same tools, and that is Crossplane.
That sentence is the door to everything else in this talk.

## Pointing the loop at your cloud

> **What does Crossplane add to my cluster?**

Crossplane installs into the cluster you run today.<cite>[^4]</cite>
Providers are packages that add new Kubernetes APIs and map them to the API of one cloud.<cite>[^5]</cite>
Install a provider, and the cluster gains a new API to watch and to change.<cite>[^5]</cite>
Crossplane is a control plane framework that builds on Kubernetes.<cite>[^4]</cite>
Your tools keep working: kubectl, GitOps, RBAC, audit logs.<cite>[^4]</cite>
Four building blocks make up the framework.<cite>[^4]</cite>
One composes resources, one manages each piece, one runs operations, one handles packages.<cite>[^4]</cite>
Many Crossplane providers come from Upjet, a project that transforms Terraform providers into Crossplane providers.<cite>[^6]</cite>
At runtime, its controllers reuse the resource logic of Terraform and expose a plain Kubernetes API.<cite>[^6]</cite>
The AWS provider in this talk is one of them.<cite>[^6]</cite>

<figure>
  <img class="dark:hidden" src="img/04-crossplane-stack-light.png" alt="Client tools on top, the Kubernetes API and Crossplane in the middle, and cloud, Git, and Kubernetes targets below.">
  <img class="hidden dark:block" src="img/04-crossplane-stack.png" alt="Client tools on top, the Kubernetes API and Crossplane in the middle, and cloud, Git, and Kubernetes targets below.">
  <figcaption>Crossplane sits inside Kubernetes. Providers add the cloud APIs.</figcaption>
</figure>

> **What does one resource look like on both sides?**

A Terraform resource block and a Crossplane managed resource (MR) describe the same bucket.<cite>[^7]</cite>
The MR is a Kubernetes object with conditions.<cite>[^7]</cite>
A managed resource (MR) is a Kubernetes object that stands for one piece of a cloud service.<cite>[^7]</cite>
The Kubernetes object is the managed resource, and the thing in the cloud is the external resource.<cite>[^7]</cite>
Synced means the provider is watching the resource.<cite>[^7]</cite>
Ready means the resource exists and you can use it.<cite>[^7]</cite>
When reconciliation fails, Synced drops to False with a reason.<cite>[^7]</cite>
The reason reads ReconcileError or ReconcilePaused.<cite>[^7]</cite>
Run kubectl get and the two conditions appear as columns: NAME, SYNCED, READY, EXTERNAL-NAME, AGE.<cite>[^7]</cite>
The first two columns are the two conditions.<cite>[^7]</cite>
The docs use this exact Bucket as their example, so the file below invents nothing.<cite>[^7]</cite>
Namespaced means the object lives inside one namespace, the Kubernetes way to split a cluster between teams.<cite>[^8]</cite>
In v2 every MR sits in a namespace.<cite>[^8]</cite>
The API group carries `.m.` for the modern namespaced form.<cite>[^8]</cite>
The docs mark the old cluster-wide group as deprecated, on its way to removal.<cite>[^8]</cite>

The Terraform side of slide 07, `code/main.tf`:<cite>[^9]</cite>

```hcl
module "bucket" {
  source      = "./modules/s3-bucket"
  bucket_name = "kcd-demo-alpha"
  region      = "us-east-1"
  versioning  = "Enabled"
}
```

The Crossplane side, `code/managed-resource.yaml`:<cite>[^10]</cite>

```yaml
apiVersion: s3.aws.m.upbound.io/v1beta1
kind: Bucket
metadata:
  name: kcd-demo-raw
  namespace: aws
spec:
  forProvider:
    region: us-east-1
```

Same bucket, two shapes.
The two files ask for one bucket in us-east-1.
The module call sets three inputs: the bucket name, the region, and the versioning choice.
The object shows a name, a namespace, and a region under `spec.forProvider`.
The namespace aws is the namespaced rule at work.
The docs call that field block the source of truth for the external resource.<cite>[^7]</cite>
Crossplane overrides changes made outside Crossplane.<cite>[^7]</cite>

> **Who notices drift now?**

The provider re-checks every MR on a poll and fixes what no longer matches.
This is the loop from the last section, now aimed at one cloud.
The docs describe the check.<cite>[^7]</cite>
The provider looks up the resource, and if it cannot find it, it creates it.<cite>[^7]</cite>
Alongside the poll, the provider runs a full re-sync every hour.<cite>[^11]</cite>
An annotation on one MR, `crossplane.io/poll-interval`, can change that cadence.<cite>[^7]</cite>
A command-line tool cannot watch anything after it exits.<cite>[^1]</cite>
Terraform finds the same drift only at the next plan, or when the next person runs one.<cite>[^1]</cite>
Until then, the bucket can sit changed for days, and nobody hears about it.<cite>[^1]</cite>

<figure>
  <img class="dark:hidden" src="img/05-drift-light.png" alt="Two timelines: Terraform sees drift at the next apply, Crossplane fixes it at the next poll.">
  <img class="hidden dark:block" src="img/05-drift.png" alt="Two timelines: Terraform sees drift at the next apply, Crossplane fixes it at the next poll.">
  <figcaption>Same drift, different discovery time.</figcaption>
</figure>

But a real bucket is never only one resource, and that is where the talk turned.

[^4]: [Web](https://docs.crossplane.io/v2.4/whats-crossplane/) - Crossplane documentation - "What's Crossplane?"

[^5]: [Web](https://docs.crossplane.io/v2.4/packages/providers/) - Crossplane documentation - "Providers"

[^6]: [Web](https://github.com/crossplane/upjet) - Crossplane - "Upjet README"

[^7]: [Web](https://docs.crossplane.io/v2.4/managed-resources/managed-resources/) - Crossplane documentation - "Managed Resources"

[^8]: [Web](https://docs.crossplane.io/v2.4/whats-new/) - Crossplane documentation - "What's New"

[^9]: File: `code/main.tf` in the talk materials.

[^10]: File: `code/managed-resource.yaml` in the talk materials.

[^11]: [Web](https://github.com/crossplane-contrib/provider-upjet-aws/blob/main/cmd/provider/s3/zz_main.go) - provider-upjet-aws source - "cmd/provider/s3/zz_main.go"

## One small object, a whole stack

> **Why is one secure bucket never one resource?**

A bucket fit for a platform needs versioning, a public access block, and more, each one a managed resource, multiplied by teams and environments.
Each team and each environment needs its own copy of that pile, a copy you write by hand and keep in sync.
The talk's pipeline builds three managed resources: a bucket, a versioning object, and a public access block.<cite>[^18]</cite>
The recorded demo ran a fuller pipeline: ownership controls and server-side encryption join the same three, five children in all.<cite>[^27]</cite>
The figure below shows only what one hardened bucket needs.

<figure>
  <img class="dark:hidden" src="img/06-too-low-level-light.png" alt="Six managed resource boxes multiplied by teams and environments into a wall of duplicates.">
  <img class="hidden dark:block" src="img/06-too-low-level.png" alt="Six managed resource boxes multiplied by teams and environments into a wall of duplicates.">
  <figcaption>One secure bucket is several managed resources, and the pile multiplies.</figcaption>
</figure>

> **How do I hide that pile behind one small thing?**

You write an XRD, a schema for your own API, and Crossplane turns it into a CRD that kubectl can list.
A CRD is the Kubernetes object that registers a new API type.
When you apply the XRD, Crossplane creates a matching CRD for it.<cite>[^13]</cite>
From then on, `kubectl get` lists the new kind like it lists pods.
The pile does not disappear, but it hides behind one small API of your own.
The schema inside is plain OpenAPI v3, one schema per version, the schema language Kubernetes CRDs use.<cite>[^13]</cite>
Ours sets the scope to Namespaced, which is the default in v2.<cite>[^13]</cite>
It defines three fields: bucketName, region, and versioning, and versioning starts as Suspended unless you say otherwise.<cite>[^12]</cite>

[^13]: [Web](https://docs.crossplane.io/v2.4/composition/composite-resource-definitions/) - Crossplane documentation - "Composite Resource Definitions"
[^12]: File: `code/xrd.yaml` in the talk materials.

Our XRD, `code/xrd.yaml`:

```yaml
apiVersion: apiextensions.crossplane.io/v2
kind: CompositeResourceDefinition
metadata:
  name: xs3buckets.aws.example.org
spec:
  scope: Namespaced
  group: aws.example.org
  names:
    kind: XS3Bucket
    plural: xs3buckets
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
              required: [bucketName, region]
              properties:
                bucketName:
                  type: string
                region:
                  type: string
                versioning:
                  type: object
                  default: {}
                  properties:
                    status:
                      type: string
                      enum: [Enabled, Suspended]
                      default: Suspended
```

> **What does the app team write, then?**

A small object called a composite resource (XR): a name, a namespace, and the three fields the XRD defined.
An XR is an instance of the API that an XRD creates.
It looks like any other Kubernetes object, because it is one.
In v2 the XR can be namespaced, so it lives beside the workloads of one team.
Claims were the old v1 wrapper objects around an XR.
For namespaced XRs they are gone, because there is no longer a need for them.<cite>[^8]</cite>
The official Crossplane blog describes the same idea: each XR is exposed as an API endpoint of its own.<cite>[^1]</cite>
Ours is named demo-alpha and lives in the namespace aws.<cite>[^14]</cite>
It sets bucketName to kcd-demo-alpha, region to us-east-1, and versioning to Enabled.

[^14]: File: `code/xr.yaml` in the talk materials.

What the app team writes, `code/xr.yaml`:

```yaml
apiVersion: aws.example.org/v1alpha1
kind: XS3Bucket
metadata:
  name: demo-alpha
  namespace: aws
spec:
  bucketName: kcd-demo-alpha
  region: us-east-1
  versioning:
    status: Enabled
```

> **And what turns that small object into real resources?**

The pipeline of the Composition: a go-template function renders the managed resources, and the auto-ready function marks the XR Ready when its children are ready.
A Composition is a pipeline of functions that says what to build for an XR.
A function is a small server that turns the spec of an XR into the resources it needs.

The docs describe a Composition as a template for creating several Kubernetes resources as one composite resource.<cite>[^15]</cite>
Crossplane calls the functions of the pipeline in order.
Each function gets the observed state and the step input, and returns its desired state.
The desired state of the last one wins, and Crossplane applies it to the cluster.<cite>[^15]</cite>
In v2 this pipeline is also the only pattern, because the old built-in patch-and-transform is gone.

[^15]: [Web](https://docs.crossplane.io/v2.4/composition/compositions/) - Crossplane documentation - "Compositions"

The first step of our pipeline runs function-go-templating.
Its input is a Go template with the same `{{ }}` syntax as Helm, and the helper `setResourceNameAnnotation` gives each child a stable name.<cite>[^16]</cite>
The template reads the spec of the XR through `.observed.composite.resource`.<cite>[^16]</cite>
So bucketName and region flow straight from the XR into the resources.
The head of our pipeline file shows that step.<cite>[^17]</cite>

[^16]: [Web](https://github.com/crossplane-contrib/function-go-templating) - crossplane-contrib - "function-go-templating"
[^17]: File: `code/composition.yaml` in the talk materials.

The head of the pipeline, `code/composition.yaml`:

```yaml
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
            {{- $spec := .observed.composite.resource.spec }}
            {{- $versioning := default (dict) $spec.versioning }}
            ---
            apiVersion: s3.aws.m.upbound.io/v1beta1
            kind: Bucket
            metadata:
              name: {{ $spec.bucketName }}
              annotations:
                {{ setResourceNameAnnotation "bucket" }}
            spec:
              forProvider:
                region: {{ $spec.region }}
              providerConfigRef:
                name: default
                kind: ClusterProviderConfig
```

A second step runs function-auto-ready, which marks the XR Ready when all composed resources are ready.<cite>[^15]</cite>
The template carries no readiness logic, because the function handles readiness for it.

You can try the whole pipeline before anything reaches a cluster.
Run `crossplane render xr.yaml composition.yaml functions.yaml` on your laptop.
The three arguments are the small object, the pipeline, and the list of functions.
The command prints the resources the pipeline creates for your object.
Docker runs the functions, and no cluster is needed.
You can test template changes this way before anyone applies anything.
The v2.4 docs spell the same command `crossplane composition render`.<cite>[^19]</cite>

[^19]: [Web](https://docs.crossplane.io/cli/v2.4/command-reference/) - Crossplane documentation - "CLI Command Reference"

My local run of that command produced `code/rendered.yaml`.
The output lists the three children and reports Ready False with the message `Unready resources: bucket, pab, and versioning`.<cite>[^18]</cite>
Nothing on a laptop can fulfill the resources, so the offline result stops at `Creating`.
Those names come from the `setResourceNameAnnotation` calls in the pipeline file.

[^18]: File: `code/rendered.yaml` in the talk materials.

![A terminal view of the XR demo-alpha listing five composed children, all complete.](img/07-xr-children.png "A real capture from the demo cluster: one XR, five children, complete.")

One small object in, five managed resources out, and every one of them reports its own status.
The next section is the map for people who think in Terraform modules.

## If you think in Terraform modules

> **If I think in Terraform modules, what is the map?**

Think of it as variables becoming the XRD schema and the module body becoming the Composition. The module call becomes an XR, the state file becomes etcd, and apply once becomes reconcile always. Our bucket XRD carries bucketName, region, and versioning, and those three play the variable role. In the same spirit, the module body lists the resources each call creates.

Etcd is the database where Kubernetes stores object state. Crossplane writes the state record there through an unmodified API server.<cite>[^20]</cite> One warning: the mapping is only our analogy.

[^20]: [Web](https://blog.crossplane.io/introducing-crossplane/) - Crossplane blog - "Introducing Crossplane"

The official Crossplane blog says the module equivalent is an XR, exposed as an API endpoint.<cite>[^1]</cite> The blog owns that claim. Terraform raises configuration abstraction without raising access control, and an XR gives you a normal namespaced API, so Kubernetes RBAC applies.<cite>[^1]</cite>

That, to me, is the bigger idea hiding in the map.

<figure>
  <img class="dark:hidden" src="img/08-module-mapping-light.png" alt="Five paired rows mapping Terraform ideas to Crossplane ideas, from variables to XRD schema and apply once to reconcile always.">
  <img class="hidden dark:block" src="img/08-module-mapping.png" alt="Five paired rows mapping Terraform ideas to Crossplane ideas, from variables to XRD schema and apply once to reconcile always.">
  <figcaption>Think of it as a mental map from Terraform modules to Crossplane, an analogy, not an equality.</figcaption>
</figure>

> **What do you gain, and what do you pay?**

You gain a loop that fixes drift, Kubernetes RBAC and tooling, and a PR-driven flow. You pay with no plan preview, real memory cost for CRDs, and a new model to learn. Drift gets fixed without a person running anything, changes arrive as pull requests, and Kubernetes permissions decide who changes what. Those gains came from the last three sections, so let me price the costs.

The missing plan preview is the honest cost: cloud APIs mostly have no dry-run to call.<cite>[^21]</cite> That absence shapes how teams review. Two issues track the request. Crossplane issue 1805 has been open since 2020, and issue 5477 is the most upvoted one.<cite>[^21]</cite>

[^21]: [Web](https://github.com/crossplane/crossplane/issues/1805) - Crossplane issue tracker - "Issue 1805"

The memory cost is concrete. A big provider on a small cluster pays for types it never calls. Each CRD takes about 3 MiB of API server memory, and large providers have 100+.<cite>[^22]</cite>

[^22]: [Web](https://docs.crossplane.io/latest/guides/disabling-unused-managed-resources/) - Crossplane documentation - "Disabling Unused Managed Resources"

Managed resource definitions (MRD) are the answer here. MRDs tell Crossplane to skip the CRDs you do not use.<cite>[^23]</cite> You enable only the kinds your platform needs.

[^23]: [Web](https://docs.crossplane.io/v2.4/managed-resources/managed-resource-definitions/) - Crossplane documentation - "Managed Resource Definitions"

The third cost is in my opinion the heaviest one: a new model to learn. Terraform muscle memory does not transfer with it. A quieter gap is breadth: the Terraform registry still covers more ground than the Crossplane side. Two tools sit in that space. If you want to keep Terraform, tofu-controller plans and waits for approval, and Atlantis runs plan or apply from PR comments.<cite>[^24]</cite>
Used that way, Terraform stays a fine tool.

[^24]: [Web](https://flux-iac.github.io/tofu-controller/use-tf-controller/plan-and-manually-apply-terraform-resources/) - tofu-controller documentation - "Plan and Manually Apply"; [Web](https://github.com/runatlantis/atlantis) - Atlantis - "Atlantis"

<figure>
  <img class="dark:hidden" src="img/09-tradeoffs-light.png" alt="A gain panel listing drift fixed, Kubernetes RBAC, and PR-driven changes next to a pay panel listing no plan preview, CRD memory cost, and a new model.">
  <img class="hidden dark:block" src="img/09-tradeoffs.png" alt="A gain panel listing drift fixed, Kubernetes RBAC, and PR-driven changes next to a pay panel listing no plan preview, CRD memory cost, and a new model.">
  <figcaption>What you gain and what you pay when the loop takes over.</figcaption>
</figure>

The last part of the talk wrapped this engine in something developers already know how to open.

## A front door made of pull requests

> **How does a change travel from a browser to a bucket?**

A form in Backstage opens a pull request, a human merges it, Argo CD syncs it, and Crossplane builds the resources. Backstage is the developer portal where teams ask for infrastructure by form. Argo CD is the GitOps controller that copies what is in Git into the cluster. Four tools, one path: form, pull request, sync, build.

The Kubernetes ingestor plugin generates the form from the XRD, so nobody maintains it by hand.
It turns every XRD into a template and registers it in the catalog.<cite>[^25]</cite>

The template shows the three fields the XRD defined, and the scaffolder writes the YAML from the answers.<cite>[^25]</cite>

The developer never touches the cluster in this flow.

Submitting runs a scaffolder step that generates the YAML, and a publish step opens the pull request on the demo repo.
The branch name carries the name of the new resource.<cite>[^25]</cite>

In the demo, a root application wires three ApplicationSets, one each for providers, modules, and resources, into Argo CD. The resources application watches the manifest folder and syncs it automatically, and Crossplane builds what the manifest asks for.<cite>[^27]</cite>

The demo also follows the Crossplane guide for the Argo CD side. That guide asks for annotation based resource tracking, a health mapping for Crossplane kinds, and one exclusion for an internal kind. With them, Argo CD can read the health of the new kinds as well.<cite>[^26]</cite>

<figure>
  <img class="dark:hidden" src="img/10-platform-flow-light.png" alt="A chain of five boxes: Backstage, pull request, Argo CD, Crossplane, AWS.">
  <img class="hidden dark:block" src="img/10-platform-flow.png" alt="A chain of five boxes: Backstage, pull request, Argo CD, Crossplane, AWS.">
  <figcaption>Every infrastructure change enters as a pull request.</figcaption>
</figure>

> **What does that look like, step by step?**

In the recorded demo I created a bucket named kcd-demo-gamma, and every step left a trail. The trail runs from a browser, through Git, into the cluster, and out to the mock cloud.<cite>[^27]</cite>

The demo runs Crossplane 2.3.1, provider-aws v2.6.3, and function-go-templating v0.12.1.<cite>[^27]</cite>
Those minor versions are older than the v2.4 docs I cite above.

Ministack is a local mock of AWS, so the whole story runs on one laptop. A helmfile installs Argo CD, Crossplane, and ministack into one Kubernetes cluster, and no real cloud account exists anywhere in this story. The mock answers the same calls a real S3 endpoint answers.<cite>[^27]</cite>

Seven steps tell the story, six of them as screenshots, and the merge between them leaves no picture.

![The Backstage review step for a new bucket named kcd-demo-gamma with versioning set to Suspended.](img/11-create-form.png "Step 1: the developer fills a form generated from the XRD.")

The developer fills the form with the name `kcd-demo-gamma`, the namespace `aws`, and versioning set to Suspended. The region field has no default, so it got `us-east-1` by hand. The Review step shows every value before anything is created.<cite>[^27]</cite>

![A GitHub pull request adding one new file with the XS3Bucket manifest for kcd-demo-gamma.](img/12-pr-create-diff.png "Step 2: Backstage opened a pull request with the manifest.")

Backstage opened a pull request that adds one file, `crossplane/resources/aws/kcd-demo-gamma.yaml`. The file holds the whole XR, ready for review.<cite>[^27]</cite>

A human reviews and merges the pull request.

![Argo CD showing the resources application healthy and synced with the new XR and its children.](img/13-argo-synced.png "Step 4: Argo CD synced the merged manifest into the cluster.")

Argo CD syncs the commit, the application goes Healthy, and the new XR appears with its children. The health of the application mirrors the Ready condition of the XR. The whole hop from merge to Ready takes under two minutes.<cite>[^27]</cite>

![A terminal showing the XR ready with versioning Suspended, and a read of the mock AWS confirming Suspended.](img/14-proof-suspended.png "Step 5: the XR says Ready while versioning stays Suspended, as asked.")

The XR reports Ready while versioning stays Suspended. The same value shows in two places, the Kubernetes object and the mock cloud. A read against the mock AWS confirms `<Status>Suspended</Status>`.<cite>[^27]</cite>

> **And a change to something that already exists?**

The same trail runs again. A second form sets versioning to Enabled, a two-line diff shows it, and the mock AWS console confirms it.<cite>[^27]</cite>

![A GitHub pull request changing versioning status from Suspended to Enabled in two lines.](img/15-pr-update-diff.png "The update story starts the same way: a form, then a pull request.")

The update form comes prefilled with the current values, so the only change was the versioning select.<cite>[^27]</cite>

The update pull request turns Suspended into Enabled. The diff shows the same line twice, with the old value above the new.<cite>[^27]</cite>

![The mock AWS resource browser showing versioning enabled for kcd-demo-gamma.](img/16-stackport-enabled.png "After the sync, the mock AWS console reports Enabled.")

After the sync, the mock AWS resource browser reports Enabled. Same bucket, same card, different badge.<cite>[^27]</cite>

> **So what are the three things worth remembering?**

A loop beats a run, your own API beats a pile of resources, and a pull request beats a direct apply.
The loop keeps watching after the run stops, so drift gets fixed without anyone asking.
Your own API means the app team writes one small XR while the Composition builds the managed resources.
The pull request door means every change arrives as a diff someone approves.

## TL;DR

A loop beats a run:

- **The loop never stops.** The provider re-checks every managed resource and fixes drift without a person running anything.
- **Your own API.** An XRD defines the fields, a Composition builds the resources, and the app team writes one small XR.
- **A pull request as the only door.** Review, history, and rollback come with the workflow.

Crossplane turns your cloud into Kubernetes APIs, and Terraform stays a fine tool beside it. This is a different bargain.

### Next Up

The next post shows the finished platform: Backstage as the portal, Crossplane as the engine, Argo CD as the delivery pipeline.

Have a good day!

[^25]: [Web](https://github.com/TeraSky-OSS/backstage-plugins) - TeraSky OSS - "Kubernetes Ingestor"
[^26]: [Web](https://docs.crossplane.io/v2.4/guides/crossplane-with-argo-cd/) - Crossplane documentation - "Crossplane with Argo CD"
[^27]: Demo repo: ditwrd/demo-backstage-crossplane-argo, public on GitHub.
