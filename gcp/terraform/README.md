# Metaflow Set up Guide

## Overview

Metaflow is an open-source framework for building and managing real-life machine learning workflows.

In order to provide its various functionality, Metaflow needs to deploy several pieces of infrastructure using Terraform.

The folloing infra is deployed in this build:
- Google Kubernetes Engine (GKE): Handles compute (CPU & GPU) management
- Network Layer: Private subnetwork for internal communication between various infra components
- Storage Bucket: Supports Metaflow auto versioning
- Database: ???
- Artifact Store: Allows users to push custom docker images, that can be retrieved by GKE compute instances
- Service Accounts: Accounts with various permissions to access deployed infra


This guide provides instructions for:
- [Setting up a new Metaflow Stack](#new-user-setup-admin)
- [Setting up a new user](#new-user-setup-user)


## Pre Requisites

This is needed for both new stack and new users.

### Terraform Tooling

- Install Terraform following [these instructions](https://learn.hashicorp.com/tutorials/terraform/install-cli)
- Clone the [Atelico Metaflow Terraform Template](https://github.com/atelico/metaflow-tools)

### GCP CLI

- The GCP CLI, `gcloud`, will be used by terraform for authentication purposes
- Install the `gcloud` CLI tool following [these instructions](https://cloud.google.com/sdk/docs/install-sdk)

### kubectl

- Standard CLI tool for working with Kubernetes clusters (GKE, in our case)
- Install `kubectl` following [these instructions](https://kubernetes.io/docs/tasks/tools/#kubectl)


## Setting up a new stack

### Initialization and Authentication

1. Create a new Project in Google Cloud Console, noting the PROJECT_ID.
2. Log into GCP via CLI 
	```
	$ gcloud auth login
	$ gcloud auth application-default login
	```
3. Set `gcloud` active project
	```
	$ gcloud config set project <PROJECT_ID>
	```

4. `cd` into `metaflow-tools/gcp/terraform` and initialize terraform
	```
	$ cd metaflow-tools/gcp/terraform
	$ terraform init
	```
5. Create a file `FILE.tfvars` in `metaflow-tools/gcp/terraform` with following content. `FILE` can be any meaningful name, e.g., `metaflow.tfvars`.

	```
	org_prefix = "<ORG_PREFIX>"
	project = "<GCP_PROJECT_ID>"
	```

### Applying Terraform

There are three stages to the creation of the Metaflow stack:

1. Enabling GCP APIs (e.g. Compute Enginer API, Network API, ...)
2. Provisioning the Infrastructure: This instructs GCP to create the infrastructure components specified by terraform.
3. Deplying various Metaflow services to the GKE Cluster: Several micro services keep metaflow running (e.g. collecting metadata). This step initializes them on our newly provisioned GKE.

---

1. __Enable GCP APIs__
	
	```
	$ terraform apply -target=module.apis -var-file=FILE.tfvars
	```


	#### Interlude: Requesting Compute Quotas 

	In a new project, the default quotas may be low (and sometimes zero). In order to successfully deploy the stack, we need to verify and increase our quotas.


	- GPUS: Increase the `GPUS_ALL_REGION` quota to at least 1. This is the miniumum and is usually accepted automatically. Anything greater might require reuqesting via different channels.
	- By default, we use the `nvidia-l4` GPU, for which the default quota is 1. If the GPU pools are set up with different GPU types (e.g. `A100`) (See `gpu_type` in `~./variables.tf`), then we need to ensure that we have sufficient quota before intializing the stack. 
	- Go to [here](https://console.cloud.google.com/iam-admin/quotas) to manage project quotas.


2. __Provision GCP Infra__
	
	```
	$ terraform apply -target=module.infra -var-file=FILE.tfvars
	``` 

3.  __Deploy Metaflow services__

	```
	$ terraform apply -target=module.services -var-file=FILE.tfvars
	```
	

At this point, the Metaflow stack should be up and running!


## New User Setup (Admin)

1. Navigate to Project [e.g. metaflow-poc] on Google Cloud Console 
2. Navigate to IAM section
3. Select "Grant Access"
4. Under "New Principals" enter new user's email and select "Editor" Role under "Basic" Roles
5. Done!



## New User Setup (User)

0. Ensure that the necessary [pre-requisite tools](#pre-requisites) are installed.


1. Login with gcloud CLI. Login as a sufficiently capabable user: 

	```
	$ gcloud auth application-default login
	```

2. Configure your local Kubernetes context to point to the the right Kubernetes cluster:

	```
	$ gcloud container clusters get-credentials gke-metaflow-default --region=<CLUSTER-REGION>
	```

3. Configure Metaflow. Copy `config.json` to `~/.metaflowconfig/config.json`:
	
	```
	$ cp config.json ~/.metaflowconfig/config.json
	```

	Note: Ask admin for `config.json`.

4. Port Fowarding:

	Due to the manner in which Metaflow set up the networking, there is no publicly accessible endpoint for the metaflow services running in the GKE. Metaflow has provided a script, `forward_metaflow_ports.py`, that performs the neccessary kubectl port forwarding. Since we do not want to run this everytime we run Metaflow, we run this as a background process.

	See [here](https://docs.outerbounds.com/engineering/deployment/gcp-k8s/advanced/#authenticated-public-endpoints-for-metaflow-services) for more details.

	To set up port forwarding as a persistent process, do the following:

	1. Move port-fowarding script to stable location

	```
	$ mkdir -p ~/Library/Application\ Support/metaflow
	$ cp forward_metaflow_ports.py ~/Library/Application\ Support/metaflow/
	```
	
	2.  Use `launchd` to run script in background

	```
	$ mkdir -p ~/Library/LaunchAgents
	```

	```
	$ cat <<EOF > ~/Library/LaunchAgents/com.metaflow.portforward.plist
	<?xml version="1.0" encoding="UTF-8"?>
	<plist version="1.0">
	<dict>
	  <key>Label</key>
	  <string>com.metaflow.portforward</string>
	  <key>EnvironmentVariables</key>
	  <dict>
	    <key>PATH</key>
	    <string>$(dirname "$(which gke-gcloud-auth-plugin)"):$(dirname "$(which brew)"):/usr/local/bin:/usr/bin:/bin</string>
	    <key>KUBECONFIG</key>
	  	<string>$HOME/.kube/config</string>
	  	<key>CLOUDSDK_CONFIG</key>
		<string>$HOME/.config/gcloud</string>
	  </dict>
	  <key>ProgramArguments</key>
	  <array>
	    <string>/usr/bin/python3</string>
	    <string>-u</string>
	    <string>$HOME/Library/Application Support/metaflow/forward_metaflow_ports.py</string>
	  </array>
	  <key>RunAtLoad</key>
	  <true/>
	  <key>KeepAlive</key>
	  <true/>
	  <key>StandardOutPath</key>
	  <string>$HOME/Library/Application Support/metaflow/metaflow-portforward.log</string>
	  <key>StandardErrorPath</key>
	  <string>$HOME/Library/Application Support/metaflow/metaflow-portforward.err.log</string>
	</dict>
	</plist>
	EOF
	```
	
	```
	$ launchctl load ~/Library/LaunchAgents/com.metaflow.portforward.plist
	```
	
	3. Verify that it is running
	
	```
	$ launchctl list | grep portforward
	$ tail -f ~/metaflow-portforward.log
	```



## Docker Images

To run metaflow steps on a gpu node for machine learning purposes, a docker image with appropriate packages and drivers should be provided. Additonally metaflow natively calls `python` instead of `python3`, whereas many modern images only support `python3`, thus it is neccesary to create a symlink. We provide an example docker file in `/gcp/docker/Dockerfile` illustratiing this.


Here a few steps to get started with the suggested image:

1. Authenticate docker with Artifact Registry:
	```
	$ gcloud auth configure-docker <REGION>-docker.pkg.dev
	```
2. Build docker image:
	```
	$ cd ../docker/
	$ docker build --platform linux/amd64 -t huggingface-pytorch-training-cu129.2-9.transformers.5-40.ubuntu2404.py312-metaflow .
	```

	`--platform linux/amd64` is required. The GKE GPU pools are amd64, and on an
	Apple Silicon machine docker would otherwise build an arm64 image that cannot
	be scheduled. The build is network-bound rather than CPU-bound — `flash-attn`
	is installed from a prebuilt wheel rather than compiled — so the Rosetta
	penalty on an Apple Silicon host is not significant here.
3. Tag image for Artifact Registry:

	```
	$ docker tag huggingface-pytorch-training-cu129.2-9.transformers.5-40.ubuntu2404.py312-metaflow <METAFLOW_DEFAULT_DOCKER_REGISTRY>/huggingface-pytorch-training-cu129.2-9.transformers.5-40.ubuntu2404.py312-metaflow:latest
	```
4. Push image to registry (this may take awhile):
	```
	$ docker push <METAFLOW_DEFAULT_DOCKER_REGISTRY>/huggingface-pytorch-training-cu129.2-9.transformers.5-40.ubuntu2404.py312-metaflow:latest
	```

NB: `METAFLOW_DEFAULT_DOCKER_REGISTRY` can be obtained from `~/.metaflowconfg/confg.json`

NB: The image name encodes what is inside it, so it must be updated whenever the
corresponding `ARG` changes in `/gcp/docker/Dockerfile`:

| Segment | Meaning | Source |
| --- | --- | --- |
| `cu129` | CUDA 12.9 | `FROM nvidia/cuda:...` / `ARG CUDA` |
| `2-9` | PyTorch 2.9 | `ARG PYTORCH` |
| `transformers.5-40` | Transformers 5.4.0 | `ARG TRANSFORMERS` |
| `ubuntu2404` | Ubuntu 24.04 | `FROM nvidia/cuda:...` |
| `py312` | Python 3.12 | Ubuntu 24.04 system `python3` |



## Troubleshooting 

1. A common issue is requests timing out when launching a run (e.g `python myflow.py run`). There are generally two causses for this:

	a. Authentication: Using gcloud, authentication token expires after some period of inactivity. Therefore run the following commands:

	```
	$ gcloud auth login
	$ gcloud auth application-default login
	```

	b. Ocasionally the port-forwarding runs into some errors. Therefore, restart the port forwardining service by unloading and reloading the launchd daemon:

	```
	$ launchctl unload ~/Library/LaunchAgents/com.metaflow.portforward.plist 
	$ launchctl load ~/Library/LaunchAgents/com.metaflow.portforward.plist 
	```


















	
