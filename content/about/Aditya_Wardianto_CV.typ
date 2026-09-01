// Import the rendercv function and all the refactored components
#import "@preview/rendercv:0.3.0": *

// Apply the rendercv template with custom configuration
#show: rendercv.with(
  name: "Aditya Wardianto",
  title: "Aditya Wardianto - CV",
  footer: context { [#emph[Aditya Wardianto -- #str(here().page())\/#str(counter(page).final().first())]] },
  top-note: [ #emph[Last updated in Sept 2026] ],
  locale-catalog-language: "en",
  text-direction: ltr,
  page-size: "a4",
  page-top-margin: 2em,
  page-bottom-margin: 2em,
  page-left-margin: 2em,
  page-right-margin: 2em,
  page-show-footer: false,
  page-show-top-note: true,
  colors-body: rgb(0, 0, 0),
  colors-name: rgb(0, 0, 0),
  colors-headline: rgb(0, 0, 0),
  colors-connections: rgb(0, 0, 0),
  colors-section-titles: rgb(0, 0, 0),
  colors-links: rgb(0, 0, 0),
  colors-footer: rgb(128, 128, 128),
  colors-top-note: rgb(128, 128, 128),
  typography-line-spacing: 0.45em,
  typography-alignment: "justified",
  typography-date-and-location-column-alignment: right,
  typography-font-family-body: "XCharter",
  typography-font-family-name: "XCharter",
  typography-font-family-headline: "XCharter",
  typography-font-family-connections: "XCharter",
  typography-font-family-section-titles: "XCharter",
  typography-font-size-body: 0.9em,
  typography-font-size-name: 1.4em,
  typography-font-size-headline: 1em,
  typography-font-size-connections: 1em,
  typography-font-size-section-titles: 1.1em,
  typography-small-caps-name: false,
  typography-small-caps-headline: false,
  typography-small-caps-connections: false,
  typography-small-caps-section-titles: false,
  typography-bold-name: false,
  typography-bold-headline: false,
  typography-bold-connections: false,
  typography-bold-section-titles: true,
  links-underline: true,
  links-show-external-link-icon: false,
  header-alignment: center,
  header-photo-width: 3.5cm,
  header-space-below-name: 0.5em,
  header-space-below-headline: 0.5em,
  header-space-below-connections: 0.7em,
  header-connections-hyperlink: true,
  header-connections-show-icons: false,
  header-connections-display-urls-instead-of-usernames: true,
  header-connections-separator: "|",
  header-connections-space-between-connections: 0.5cm,
  section-titles-type: "with_full_line",
  section-titles-line-thickness: 0.5pt,
  section-titles-space-above: 0.6em,
  section-titles-space-below: 0.3em,
  sections-allow-page-break: true,
  sections-space-between-text-based-entries: 0.15cm,
  sections-space-between-regular-entries: 0.6em,
  entries-date-and-location-width: 4.15cm,
  entries-side-space: 0cm,
  entries-space-between-columns: 0.1cm,
  entries-allow-page-break: false,
  entries-short-second-row: false,
  entries-degree-width: 1cm,
  entries-summary-space-left: 0cm,
  entries-summary-space-above: 0.08cm,
  entries-highlights-bullet:  text(13pt, [•], baseline: -0.6pt) ,
  entries-highlights-nested-bullet:  text(13pt, [•], baseline: -0.6pt) ,
  entries-highlights-space-left: 0cm,
  entries-highlights-space-above: 0.3em,
  entries-highlights-space-between-items: 0.3em,
  entries-highlights-space-between-bullet-and-text: 0.3em,
  date: datetime(
    year: 2026,
    month: 9,
    day: 1,
  ),
)


= Aditya Wardianto

#connections(
  [Surabaya, Indonesia (UTC+7)],
  [#link("mailto:aditya.wardianto11@gmail.com", icon: false, if-underline: false, if-color: false)[aditya.wardianto11\@gmail.com]],
  [#link("https://ditwrd.dev/posts", icon: false, if-underline: false, if-color: false)[ditwrd.dev\/posts]],
  [#link("https://linkedin.com/in/adityawardianto", icon: false, if-underline: false, if-color: false)[linkedin.com\/in\/adityawardianto]],
  [#link("https://github.com/ditwrd", icon: false, if-underline: false, if-color: false)[github.com\/ditwrd]],
)


== Experience

#regular-entry(
  [
    #strong[DevOps Engineer 3], Cube Asia -- Singapore, Remote

  ],
  [
    Feb 2026 – present

  ],
  main-column-second-row: [
    - #strong[Build a Crossplane-based internal platform] exposing reusable infrastructure APIs through Backstage self-service, abstracting Terraform modules and Helm charts from application teams.

    - #strong[Build and operate an internal GitOps delivery platform] using ArgoCD, GitHub Actions, Vault, and self-hosted Kubernetes runners, supporting automated deployments for 50+ internal applications.

    - #strong[Plan the migration of 66\% of internal and external production server to Amazon EKS] using Terragrunt, to improve operational consistency and platform scalability.

    - #strong[Reduced observability costs by \~88\%] by redesigning the observability stack and optimizing storage, replication, and retention trade-offs, while standardizing Prometheus alerts and Grafana dashboards with Jsonnet mixins.

    - #strong[Run 90\% of production workloads on Spot Instances with Karpenter], using Goldilocks and Vertical Pod Autoscaler to continuously right-size resource allocation.

    - #strong[Develop an open-source Crossplane provider for Snowflake] using Crossplane Upjet provider template, tracking upstream Snowflake Terraform Provider releases to maintain compatibility.

  ],
)

#regular-entry(
  [
    #strong[DevOps Engineer 2], Cube Asia -- Singapore, Remote

  ],
  [
    Oct 2024 – Feb 2026

  ],
  main-column-second-row: [
    - #strong[Imported 500+ production AWS resources into Terraform and Terragrunt], reducing infrastructure delivery from days to hours.

    - #strong[Managed 1,000+ cloud resources across 20+ Terraform modules] spanning AWS, Snowflake, and Cloudflare Zero Trust.

    - #strong[Built internal developer tooling in Go] to automate Google Workspace to Snowflake onboarding through group-based provisioning, replacing manual account setup.

    - #strong[Hardened 30+ reusable Terraform modules for SOC 2 Type II compliance], introducing secure defaults and standardized infrastructure patterns.

  ],
)

#regular-entry(
  [
    #strong[Infrastructure Engineer 2], Zero One Group -- Jakarta, Remote

  ],
  [
    Apr 2024 – Oct 2024

  ],
  main-column-second-row: [
    - #strong[Reduced CI\/CD pipeline queue times by 20\%] through workflow optimization, improving developer feedback loops.

    - #strong[Designed and implemented highly available PostgreSQL cluster] using Ansible and pgBackRest with point-in-time recovery.

    - #strong[Reduced client's Python data ingestion from minutes to seconds per file] by migrating production workloads from Pandas to Polars.

  ],
)

#regular-entry(
  [
    #strong[Infrastructure Engineer 1], Zero One Group -- Jakarta, Remote

  ],
  [
    Jan 2023 – Apr 2024

  ],
  main-column-second-row: [
    - #strong[Reduced AWS infrastructure costs by 10\%] through observability-driven optimization and platform visibility.

    - #strong[Designed and deployed production GCP infrastructure] at 45\% below the original projected cloud cost.

  ],
)

== Skills

#strong[Platform:] Kubernetes, Crossplane, ArgoCD, Helm, Backstage

#strong[Infrastructure:] Terraform, Terragrunt, AWS, GCP, Cloudflare, Docker

#strong[Observability:] Prometheus, Grafana, Loki, Jsonnet

#strong[Programming:] Go, Python, TypeScript

== Projects

#regular-entry(
  [
    #strong[#link("https://github.com/Cube-Asia/provider-upjet-snowflake")[Crossplane Snowflake Provider]]

  ],
  [
    July 2026 – present

  ],
  main-column-second-row: [
    #summary[#strong[Crossplane provider for Snowflake generated from the Upjet provider template, tracking upstream Snowflake Terraform Provider releases.]]

  ],
)

#regular-entry(
  [
    #strong[#link("https://github.com/ditwrd/demo-backstage-crossplane-argo")[Demo for Crossplane, Backstage and Argo]]

  ],
  [
    July 2026 – present

  ],
  main-column-second-row: [
    #summary[#strong[Reference implementation of a self-service developer platform using Backstage, Crossplane, ArgoCD, and Kubernetes.]]

  ],
)

#regular-entry(
  [
    #strong[#link("https://github.com/ditwrd/skills")[Skills]]

  ],
  [
    June 2026 – present

  ],
  main-column-second-row: [
    #summary[#strong[Personal collection of reusable AI-agent workflows for infrastructure automation, debugging, documentation, and software development.]]

  ],
)

== Invited Talks

#reversed-numbered-entries(
  [

+ From Terraform to Crossplane: Bringing the Control Plane to Infrastructure (2026)

+ Raft: The Algorithm That Power Kubernetes - Kubernetes Community Days Indonesia (2024)

+ Getting Started with Cloud DevOps: Ansible & Terraform Basics - Road to Jatim Developer Day (2024)
  ],
)

== Education

#education-entry(
  [
    #strong[Institut Teknologi Sepuluh Nopember], B.Eng in Biomedical Engineering -- Surabaya, Indonesia

  ],
  [
    Sept 2019 – June 2023

  ],
  main-column-second-row: [
    - #strong[Earned a 3.75\/4.00 GPA]

    - #strong[Studied automatic CAC scoring with UNET++ and a MobileNetV2 backbone]

  ],
)
