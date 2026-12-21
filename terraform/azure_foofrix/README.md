# FooFrix Azure subscription

[FooFrix](https://foofrix.uc.r.appspot.com/?component=JS&suite=speedometer3)
runs agents that profile Firefox, test performance changes, build Firefox,
and produce patches. Its launcher, scheduler, queue, results, and dashboard
remain in GCP. This dedicated Azure DevTest subscription gives the GCP launcher
a target for Windows testing. It can create VMs from an image, run tests, and
remove the VMs when finished, including runs that last more than 24 hours.
Windows workers use the existing GCS queue and report results to
`gs://foofrix-findings`.

The harness source and image provisioning scripts are in
[dpalmeiro/foofrix](https://github.com/dpalmeiro/foofrix).

This Terraform stack manages the subscription, a resource group in Central US,
a Key Vault available for Windows worker secrets, and a managed identity for the VMs.
Terraform manages the `foofrix` Compute Gallery for `win11_64_24h2` and a
dedicated `win11_64_25h2` gallery and image definition. They use the existing FXCI properties:
Windows, x64, Hyper-V V2, generalized, and the matching 24H2 or 25H2 AVD SKU.
The worker-images workflow publishes image versions. A private `artifacts`
Blob Storage container holds Azure build and image files in Standard LRS storage.
Use the FooFrix Worker Launcher application for GCP worker operations.
The older `sp-foofrix-azure-devtest` has broader subscription access.

| Identity | Access |
| --- | --- |
| FooFrix Worker Launcher | Provision disposable workers, control power on the two existing T4s and read regional compute capacity |
| Existing Relops group | Subscription Owner; Key Vault Administrator; blob read/write |
| `sp-foofrix-azure-devtest` | Subscription Contributor; Key Vault Secrets Officer; blob read/write |
| `id-foofrix-worker` | Read vault secrets; blob read/write |
| Platform Performance | Subscription Contributor; Key Vault Secrets Officer; blob read/write |
| `sp-foofrix-image-build` | Contributor on the build resource group and galleries; blob read; attach the build identity |
| `id-foofrix-image-build` | Blob read during image creation |

## Launching disposable workers

Apply `azure_foofrix` first, then `azure_ad`. Launcher roles and grants in
`../azure_ad/rbac_foofrix.tf` reference the new resource group, subnet and NSG
by Azure resource ID. Keep those IDs in sync when renaming resources.

Use `terraform output -json worker_launcher` for the client, subscription,
worker group, region, network and managed identity IDs. Choose an exact image
version replicated to West US 3. The launcher can read both Windows galleries.

Create VMs, managed disks and private NICs in `rg-foofrix-workers`. Bootstrap
using VM Run Command and extensions. Delete individual worker resources on
cleanup. The launcher cannot create or delete resource groups. The older
per-VM group workflow needs to change before it can use these permissions.

Terraform owns the dedicated network in `rg-foofrix`. The subnet NSG denies
inbound connections. The NAT gateway and its static IP provide outbound access
and incur charges even when no VMs are running. Leave the existing Speedometer
network and RDP rules unchanged. On `foofrix-win-t4-1` and `foofrix-win-t4-2`
the launcher can only read VM configuration and status, start and deallocate.

Both Google federation and the certificate grant the same launcher access.
Anyone able to run code on a new worker can use its attached
`id-foofrix-worker` identity, including its Key Vault and artifact permissions.
Treat launcher credentials accordingly.

The `azure_ad` module registers the public X.509 certificate from
`foofrix-launcher.crt`. Keep the matching private key outside Terraform and
the repository. Rotate the certificate before expiry. Google federation
remains independent of certificate rotation.

VMs can use `id-foofrix-worker` to read secrets from Key Vault.
Access to the GCS queue and results bucket requires separate Google credentials.
Blob access uses these identities through the Storage Blob Data Contributor
role on the `artifacts` container. The provisioning service can manage gallery
images through its subscription Contributor role.

FooFrix uses the same Mozilla billing profile and invoice section as fuzzing.
The daily Actual Cost, Amortized Cost, and FOCUS exports in
`../azure_billing/finops.tf` include its costs in
`safinopsdata/cost-management`. Filter by the FooFrix subscription ID to report
its costs.

Related issue: [RELOPS-2548](https://mozilla-hub.atlassian.net/browse/RELOPS-2548).

## Image builds and access setup

Apply `azure_ad` before this stack. Create the subscription with a targeted plan
for `azurerm_subscription.foofrix`, then run a full plan and apply.

The build application uses GitHub OIDC with this exact subject:
`repo:mozilla-platform-ops/worker-images:environment:foofrix-image-build`.
RELOPS-2570 must create and protect that dedicated GitHub environment and use it
in the authorized FooFrix workflow before image builds start. This subject
permits jobs that use that environment; it does not identify a workflow file.
Use environment deployment rules and the team authorization check to control access.
The workflow needs `id-token: write` and audience `api://AzureADTokenExchange`.
No image-build client secret is needed.

Configure Packer to use the existing `image_build_resource_group` output for
temporary resources. Publish to `image_gallery_name` in
`image_gallery_resource_group`, using `windows_image_definition_id` for 24H2.
For 25H2, use `windows_25h2_image_gallery_name` and
`windows_25h2_image_definition_id`. The workflow logs in with
`image_build_client_id`.
Attach `image_build_identity_id` to the temporary VM. The guest bootstrap must
use that managed identity to authenticate artifact downloads, with
`image_build_identity_client_id` to select it. The GitHub login does not provide
credentials inside the VM. Both build identities have read access to `artifacts`.

Platform Performance starts with Denis Palmeiro and Justin Link. Add Frank Doty,
Andrew Creskey, Jamie Nicol, Marc Leclair, Markus Stange, and Sky Ning after their
Entra accounts are created. Deliver Denis's temporary password through the
approved private process. He must change it and complete MFA enrollment.
Do not put credentials in Terraform or the PR.

Perf owns VM creation, deletion, and the FooFrix harness and GCP integration.
RelOps supplies the Azure resources and image-build path. RELOPS-2570 covers
Windows tooling, profiling support, startup, and image validation.

The GCS authentication design still needs agreement with Perf. If Azure managed
identity to Google Workload Identity Federation is selected, add the Entra
audience application in `azure_ad` and the Google trust and bucket grants in GCP.
Queue and state access to `foofrix-findings` in project `foofrix` needs reads,
updates, and deletes as well as uploads. Test results remain in GCS.
