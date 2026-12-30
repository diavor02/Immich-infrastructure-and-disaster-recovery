# Immich infrastructure and disaster recovery

This repository manages the Immich deployment in the primary AWS region (`ca-central-1`) and recovery infrastructure in `eu-central-1`. The recovery workflows are manually triggered from GitHub Actions.

Immich is an open-source, self-hosted application for backing up, organizing, browsing, and sharing photos and videos. It provides web and mobile clients, with the Immich server and supporting services handling media storage, database operations, and features such as machine-learning-assisted search. This repository deploys those services on AWS and documents disaster-recovery options for the deployment.

## Recovery strategies and observed durations

| Strategy | Observed job duration | What the workflow does during recovery |
| --- | ---: | --- |
| Backup and restore | **01:23** — recovery job | Provisions the recovery VM and EBS volumes from the latest completed recovery-region snapshots. The VM mounts the restored config, upload, and database volumes and starts Immich. The workflow then points the Route 53 A record at the recovery instance. |
| Warm standby | **00:24** — recovery job | Starts the already-provisioned VM, waits until EC2 reports it running, and updates Route 53 to its public IP. |
| Active-active multi-site deployment | **00:08** — recovery job | Updates Route 53 to the running recovery instance's public IP. |

## Setup before the recovery action

The table below shows what is already available after each strategy's preparation phase and before its recovery action. **✓** means the component is in place; **✗** means it is not provisioned or running yet.

| Strategy | Main-region Immich running | Recovery snapshots available | Recovery AMI available | Recovery VM provisioned | Snapshot-restored EBS volumes provisioned | Recovery networking and Elastic IP provisioned | Recovery VM running | Route 53 points to recovery Elastic IP |
| --- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| Backup and restore | ✓ | ✓ | ✓ | ✗ | ✗ | ✗ | ✗ | ✗ |
| Warm standby | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✗ | ✗ |
| Active-active multi-site deployment | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✗ |

All three recovery workflows call the main-region deployment first to ensure the main setup is functional (terraform infrastructure state is idempotent, so this job simply ensures there is no infrastructure drift). 

Recovery data volumes are provisioned from the latest completed EBS snapshots matching Immich’s volume roles in `eu-central-1`. Recovery VMs use the latest available Packer-built Immich AMI in the same region. With the Warm Standby and Active-Active Multi-Site strategies, the remaining infrastructure is also recreated so as to be up ready for the recovery job.

## Main-region infrastructure

The Terraform configuration in `main_setup/` deploys the primary Immich stack in `ca-central-1`. `main_setup/main.tf` requires Terraform 1.5.7 or later and the AWS provider 6.59 or later. It configures the default AWS provider for the main region, an aliased `dr` provider for `eu-central-1`, and common project/management tags. Terraform state uses an S3 backend whose bucket and key are supplied during workflow initialization.

The configuration creates a VPC with one public subnet, then launches a `t3.medium` EC2 instance using the provided AMI. The instance gets an Elastic IP and a security group allowing public HTTP/HTTPS; SSH is limited to the specified AWS network CIDR. Three 5 GB gp3 EBS volumes store Immich configuration, uploads, and database data. Instance user data waits for these volumes, formats only blank volumes, mounts them persistently, writes the Compose environment/configuration and TLS files, logs in to ECR, and starts the containers.

Terraform also creates the Nginx ECR repository, an instance role/profile for pulling that image and sending server logs to CloudWatch, and a 30-day CloudWatch log group. A Route 53 A record points the primary domain to the instance's Elastic IP. Region, AMI ID, storage mount paths, and database credentials are Terraform inputs; credentials are marked sensitive. The reusable `.github/workflows/deploy-main-region.yml` workflow runs Terraform plan and apply for this configuration.

## Generating the AMI

The AMI is generated manually by running `.github/workflows/generate_ami.yml` with the **Generate AMI** GitHub Actions workflow. Provide the required `ami_name` input. The workflow checks out the repository, sets up Packer 1.11.2, configures AWS credentials, initializes and validates the Packer template, and builds the image.

Packer launches a `t3.medium` builder in `ca-central-1` using the latest matching Amazon Linux 2023 x86_64 AMI. It builds an image with a 15 GB gp3 root volume, updates the operating system, and installs and enables Docker, Docker Compose, and `xfsprogs`. The resulting AMI is created in `ca-central-1` and copied to the recovery region, `eu-central-1`, for use by the recovery workflows. The Packer manifest records the generated AMI IDs, which the workflow prints by region in its logs.

The AMI name provided at dispatch is used for the image name and tags. The image is a prepared host environment; Immich itself is started by the deployment workflows.

## EC2 deployment and Nginx

`main_setup/docker-compose-ec2.yml` runs Immich Server, machine learning, Valkey, PostgreSQL, and Nginx on the EC2 host. The server exposes port `2283` only to the Compose network; Compose publishes Nginx's port `443` on the host. This keeps the application server behind a single HTTPS ingress rather than exposing its service port directly.

The Nginx image is based on `nginx:stable-alpine`; `nginx/Dockerfile` copies in `nginx/nginx.conf`. Nginx terminates TLS using `fullchain.pem` and `privkey.pem` from the read-only `main_setup/certs` mount, then reverse-proxies requests to `immich-server:2283` over the Compose network. It forwards WebSocket upgrade and client/protocol headers, and is configured for large media uploads and longer-running requests. The container provides the HTTPS entry point Immich needs.

Compose pulls the Nginx image from the project's ECR repository with `pull_policy: always`. The other services use the Immich images and pinned Valkey/PostgreSQL images; upload and database data are mounted from host paths configured through the `.env` file.

## Workflows

### Image and snapshot preparation

- `.github/workflows/generate_ami.yml` — takes the required `ami_name` input, initializes and validates the Packer template, builds the host image in `ca-central-1`, and copies it to `eu-central-1`. The workflow prints the resulting AMI IDs from the Packer manifest.
- `.github/workflows/generate_vol_snaps.yml` — creates snapshots for the three primary-region EBS volumes tagged `DlmSnapshot=true`, waits for each source snapshot to complete, then copies and waits for its encrypted copy in `eu-central-1`.

### Recovery workflows

- `.github/workflows/backup_and_restore_recovery_test.yml` — first deploys the main region and applies the base `recovery_setup` configuration. It then copies the backup-and-restore Terraform files into `recovery_setup/`, writes the TLS files from GitHub secrets, applies the recovery resources using the latest eligible recovery-region snapshots, and updates the Route 53 A record to the new recovery Elastic IP. It reports the deployment job duration.
- `.github/workflows/warm_standby_recovery_test.yml` — deploys the main region, then calls `prepare-recovery-infrastructure.yml` with `stop_instance: true`. Preparation provisions the recovery VM and snapshot-restored volumes, then stops the VM. The recovery job starts it, waits for EC2's `instance-running` state, updates Route 53 to the recovery Elastic IP, and reports recovery duration.
- `.github/workflows/active_active_recovery_test.yml` — exercises the active-active multi-site deployment: it deploys the main region, then calls the preparation workflow with `stop_instance: false`, leaving the recovery VM running alongside the main-region VM. The recovery job updates Route 53 to the recovery Elastic IP and reports recovery duration; it does not start the VM.

The Packer template and its variable defaults are in `generate_ami/immich.pkr.hcl` and `generate_ami/variables.pkr.hcl`.
