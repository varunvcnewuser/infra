Of course! 😊 Let's break this down step by step, in simple English, so you understand what this GitHub Actions workflow does, why each section exists, and how Terraform gets deployed to AWS.

1. First, what is this file?

This is a GitHub Actions CI/CD pipeline for Terraform.

Its job is to automatically manage your AWS infrastructure using Terraform.

Think of it like this:

- GitHub Actions = The automation system.
- Terraform = The infrastructure management tool.
- AWS = Where your infrastructure runs.
- GitHub Secrets = Where sensitive information (passwords and keys) is stored.
- Approval gate = A person must approve before infrastructure changes are applied.

Your workflow has three main operations:

Three ways this pipeline can run

1Pull Request

Terraform Plan only. Checks what would change without applying it.

2Push or merge to main

Plan → Manual approval → Apply changes to AWS.

3Manual workflow dispatch

You choose whether to plan, apply, or destroy the dev environment.

Let's understand each section.

2. Workflow name

yaml

name: Terraform Infrastructure

This is simply the name of your GitHub Actions workflow.

When you open GitHub → Actions, you will see:

Terraform Infrastructure

It doesn't execute anything by itself.

3. When should this workflow run?

This is one of the most important sections.

yaml

on:
  push:
    branches: [main]
    paths:
      - 'envs/dev/**'
      - 'modules/**'

This means:

Whenever someone pushes code to the main branch, GitHub checks whether the changed files are inside:

- envs/dev/
- modules/

If yes, the workflow runs.

For example:

File changed | Workflow runs?
envs/dev/main.tf | Yes
envs/dev/variables.tf | Yes
modules/vpc/main.tf | Yes
README.md | No
envs/prod/main.tf | No

Why?

Because this pipeline is specifically configured to manage your development environment.

Pull request trigger

yaml

pull_request:
  branches: [main]
  paths:
    - 'envs/dev/**'
    - 'modules/**'

This means:

When someone creates a PR targeting main, and changes Terraform files in those folders, GitHub runs the workflow.

But remember:

A PR only runs the plan job in this workflow. It does not apply infrastructure changes.

This lets you review Terraform changes before merging.

Manual trigger

yaml

workflow_dispatch:
  inputs:
    action:
      description: 'Terraform action'
      required: true
      default: 'plan'
      type: choice
      options: [plan, apply, destroy]

This allows you to manually start the workflow from GitHub.

You get a dropdown with three choices:

Terraform action

Available options

Dropdown

- plan – Check infrastructure changes.
- apply – Create or update infrastructure.
- destroy – Delete the dev infrastructure.

There is also:

yaml

confirm_destroy:
  description: 'Type "destroy" to confirm destruction'
  required: false
  default: ''

This is an additional safety mechanism.

If you select destroy, you must also manually type:

text

destroy

Otherwise, the destroy job will not run.

4. Permissions

yaml

permissions:
  contents: read

This defines what permissions the GitHub Actions workflow has.

contents: read means the workflow can read your repository files.

For example:

- Download your Terraform code.
- Read your .tf files.
- Checkout your repository.

It cannot automatically write changes to your repository.

5. Environment variables

yaml

env:
  TF_VERSION: '1.15.6'
  AWS_REGION: 'ap-southeast-2'

These are variables available throughout the workflow.

TF_VERSION

Specifies which Terraform version to install.

AWS_REGION

Specifies which AWS region Terraform should work with.

ap-southeast-2 means Sydney, Australia.

Instead of writing these values repeatedly, you define them once and reuse them.

For example:

yaml

terraform_version: ${{ env.TF_VERSION }}

GitHub replaces that expression with the value 1.15.6.

6. Concurrency

yaml

concurrency:
  group: terraform-${{ github.ref }}
  cancel-in-progress: false

This section prevents certain Terraform workflows from running simultaneously.

Why is this important?

Imagine:

1. Developer A starts Terraform Apply.
2. Developer B starts another Terraform Apply.
3. Both try to modify the same AWS infrastructure and Terraform state.

This can cause state conflicts.

So:

yaml

group: terraform-${{ github.ref }}

Creates a concurrency group based on the Git reference (branch or ref).

And:

yaml

cancel-in-progress: false

Means an existing running workflow will not be cancelled just because another run starts.

Important: This helps prevent overlapping runs for the same concurrency group, but it doesn't guarantee that every run will execute in order. GitHub can replace pending runs, and different refs can have different groups.

7. Plan job — The most important section

yaml

jobs:
  plan:
    name: Terraform Plan
    runs-on: ubuntu-latest

This defines your first job.

It tells GitHub:

- Create an Ubuntu virtual machine.
- Run Terraform commands inside it.
- Execute the plan process.

Think of this as a temporary computer created by GitHub.

Working directory

yaml

defaults:
  run:
    working-directory: envs/dev

This means all shell commands will run from:

text

envs/dev/

For example, if you execute:

bash

terraform init

GitHub effectively runs it inside your dev Terraform directory.

Step 1: Checkout repository

yaml

- uses: actions/checkout@v5

What does this do?

It downloads your GitHub repository into the temporary Ubuntu machine.

Without this, the runner wouldn't have access to your Terraform files.

Step 2: Install Terraform

yaml

- name: Setup Terraform
  uses: hashicorp/setup-terraform@v4
  with:
    terraform_version: ${{ env.TF_VERSION }}

This installs the Terraform version you specified earlier.

In your case:

text

Terraform 1.15.6

Now the runner can execute Terraform commands.

Step 3: Configure AWS credentials

yaml

- name: Configure AWS credentials
  uses: aws-actions/configure-aws-credentials@v5
  with:
    aws-access-key-id: ${{ secrets.AWS_ACCESS_KEY_ID }}
    aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
    aws-region: ${{ env.AWS_REGION }}

This is extremely important.

Terraform needs AWS credentials to communicate with AWS.

Where do these credentials come from?

GitHub repository secrets.

For example:

GitHub secret | Purpose
AWS_ACCESS_KEY_ID | AWS access key
AWS_SECRET_ACCESS_KEY | AWS secret key

You configure these under:

GitHub Repository → Settings → Secrets and variables → Actions → Secrets.

The workflow retrieves them using:

yaml

${{ secrets.AWS_ACCESS_KEY_ID }}

Why use secrets?

Because you should never hardcode AWS credentials inside Terraform files or GitHub workflow YAML.

Step 4: Terraform Format Check

yaml

- name: Terraform Format Check
  id: fmt
  run: terraform fmt -check -recursive
  continue-on-error: true

This checks whether your Terraform files follow standard formatting.

For example:

Bad formatting:

hcl

resource "aws_s3_bucket" "demo" {
bucket="my-bucket"
}

Proper formatting:

hcl

resource "aws_s3_bucket" "demo" {
  bucket = "my-bucket"
}

Command:

bash

terraform fmt -check -recursive

- fmt = Terraform formatter.
- -check = Check formatting without changing files.
- -recursive = Check subdirectories too.

What does this mean?

If formatting is incorrect, the step reports a failure, but:

yaml

continue-on-error: true

allows the workflow to continue.

So currently, formatting problems do not block deployment.

Step 5: Terraform Init

yaml

- name: Terraform Init
  id: init
  run: terraform init

This initializes your Terraform project.

What happens during initialization?

1. Downloads required Terraform providers.
2. Configures the backend for storing Terraform state.
3. Initializes Terraform modules.
4. Prepares the working directory.

For example, if you're using AWS resources, Terraform downloads the AWS provider.

Think of terraform init as preparing Terraform before it can work.

Step 6: Terraform Validate

yaml

- name: Terraform Validate
  id: validate
  run: terraform validate -no-color

This checks whether your Terraform configuration is valid.

For example, it checks:

- Correct Terraform syntax.
- Valid resource configuration.
- Correct argument structures.
- Valid module configuration.

It does not check whether AWS will actually allow the infrastructure changes.

Step 7: Terraform Plan

This is where the real planning happens.

yaml

- name: Terraform Plan
  id: plan
  run: |
    terraform plan \
      -var="db_password=${{ secrets.DEV_DB_PASSWORD }}" \
      -var="jwt_secret=${{ secrets.DEV_JWT_SECRET }}" \
      -var="github_org=${{ vars.GH_ORG }}" \
      -out=tfplan \
      -no-color
  continue-on-error: true

Let's understand it.

First:

bash

terraform plan

Terraform compares:

- Your desired infrastructure (Terraform code).
- Your existing infrastructure (AWS).
- Your current Terraform state.

Then it calculates what needs to change.

For example:

Example Terraform Plan output

+ Create

2 resources

~ Update

1 resource

- Destroy

0 resources

Terraform will perform 3 actions.

Now, what are these variables?

bash

-var="db_password=..."
-var="jwt_secret=..."
-var="github_org=..."

They pass values into your Terraform variables.

For example, your Terraform code might contain:

hcl

variable "db_password" {
  type      = string
  sensitive = true
}

The workflow passes the actual password from GitHub Secrets.

What does -out=tfplan do?

This is very important.

It saves the generated Terraform plan into a file named:

text

tfplan

Why?

Because you want to apply the exact plan that was reviewed, rather than generating a completely new plan later.

What does continue-on-error: true do?

It allows the next step to execute even if Terraform Plan fails.

This is intentional because the next step checks whether the plan failed.

Step 8: Check plan status

yaml

- name: Check plan status
  if: steps.plan.outcome == 'failure'
  run: exit 1

This checks the previous Terraform Plan step.

If the plan failed:

yaml

steps.plan.outcome == 'failure'

Then:

bash

exit 1

This explicitly fails the job.

Why did we need this?

Because we used:

yaml

continue-on-error: true

on the Terraform Plan step.

This allows us to inspect the result before deciding whether the job should fail.

Step 9: Release state lock on failure

yaml

- name: Release state lock on failure
  if: failure() || cancelled()

Terraform uses a state lock to prevent multiple operations from modifying the same state simultaneously.

Imagine Terraform is updating your infrastructure.

It locks the state so another Terraform process cannot modify it at the same time.

This step attempts to remove the lock file from S3 if the workflow fails or is cancelled.

bash

aws s3 rm s3://${{ vars.TF_STATE_BUCKET }}/envs/dev/terraform.tfstate.tflock || true

Important warning: Manually deleting an S3 lock file can be dangerous. If another Terraform process still owns the lock, deleting it could allow concurrent state modifications. You should normally use Terraform's native lock recovery mechanisms after confirming the original operation has stopped.

Step 10: Upload plan file

yaml

- name: Upload plan file
  if: steps.plan.outcome == 'success'
  uses: actions/upload-artifact@v6

After Terraform Plan succeeds, the generated tfplan file gets uploaded as a GitHub Actions artifact.

yaml

name: tfplan
path: envs/dev/tfplan
retention-days: 1

This means:

- Artifact name: tfplan.
- File uploaded: envs/dev/tfplan.
- Stored for: 1 day.

Why upload it?

Because the next job (Apply) needs this exact plan file.

8. Apply job — Actually creates or updates AWS infrastructure

Now we move to the second job.

yaml

apply:
  name: Terraform Apply
  runs-on: ubuntu-latest
  needs: plan

The important part is:

yaml

needs: plan

It means:

Apply cannot start until the Plan job has completed successfully.

Now look at this condition:

yaml

if: |
  (github.ref == 'refs/heads/main' && github.event_name == 'push') ||
  (github.event_name == 'workflow_dispatch' && github.event.inputs.action == 'apply')

This controls when Apply is allowed to run.

There are two scenarios.

Scenario 1: Push to main

yaml

github.ref == 'refs/heads/main' &&
github.event_name == 'push'

When someone pushes or merges changes into main, Apply becomes eligible to run.

Scenario 2: Manual Apply

yaml

github.event_name == 'workflow_dispatch' &&
github.event.inputs.action == 'apply'

When someone manually starts the workflow and selects apply, Apply becomes eligible.

Approval gate

yaml

environment: dev

This is an important security feature.

It tells GitHub that this job uses the dev environment.

If you configure required reviewers under:

GitHub → Settings → Environments → dev

GitHub pauses the job until an authorized person approves it.

What happens during approval?

1. Terraform Plan completes
   GitHub has generated and uploaded the plan.
2. Apply job waits
   GitHub displays a pending approval.
3. Reviewer approves
   An authorized person reviews and approves the deployment.
4. Terraform Apply executes
   Infrastructure changes are applied to AWS.

Important: Merely writing environment: dev does not automatically create an approval gate. You must configure required reviewers in GitHub Environment settings.

Apply steps

The Apply job repeats:

1. Checkout repository.
2. Install Terraform.
3. Configure AWS credentials.
4. Initialize Terraform.

Then:

yaml

- name: Download plan file
  uses: actions/download-artifact@v7
  with:
    name: tfplan
    path: envs/dev

This downloads the tfplan artifact generated by the Plan job.

Finally:

bash

terraform apply \
  -auto-approve \
  -no-color \
  tfplan

This applies the saved Terraform plan.

What does -auto-approve mean?

It skips Terraform's interactive confirmation.

Why is that okay here?

Because the GitHub Environment approval is supposed to happen before this command runs.

So you have two levels:

- GitHub approval: Human approval.
- Terraform auto-approve: No additional interactive confirmation inside Terraform.

9. Destroy job — Delete the dev infrastructure

Now let's look at the most dangerous operation.

yaml

destroy:
  name: Terraform Destroy

This job deletes resources managed by Terraform.

For example:

- EC2 instances.
- S3 buckets (subject to deletion requirements).
- VPCs.
- RDS databases.
- Other managed AWS resources.

When can Destroy execute?

Look at this condition:

yaml

if: |
  github.event_name == 'workflow_dispatch' &&
  github.event.inputs.action == 'destroy' &&
  github.event.inputs.confirm_destroy == 'destroy'

All three conditions must be true:

1. Workflow must be started manually.
2. Action must equal destroy.
3. Confirmation input must equal destroy.

For example:

Manual destroy example

Action

destroy

Confirmation

destroy

All conditions satisfied

Destroy job becomes eligible to run.

Approval gate

yaml

environment: dev

Just like Apply, Destroy waits for environment approval if required reviewers are configured.

Actual destroy command

bash

terraform destroy \
  -var="db_password=..." \
  -var="jwt_secret=..." \
  -var="github_org=..." \
  -auto-approve \
  -no-color

This tells Terraform to destroy the infrastructure.

Be careful: This is a real destructive operation. It can delete databases and other important resources. The confirmation input is only a workflow condition, not a guarantee that the correct resources are being targeted.

10. Let's understand the complete workflow visually

This is the most important thing to remember.

Your Terraform CI/CD pipeline

Developer changes Terraform code

Pull Request

To main

Plan onlyNo Apply

Push to main

Merge or push

PlanApproval

Apply

Manual workflow dispatch

Plan

Plan job

Apply

Plan → Approval → Apply

Destroy

Confirmation → Approval → Destroy

AWS Dev Infrastructure

Created, updated, or destroyed

11. Important things I would improve in your workflow

Your workflow is a good starting point, but there are a few things you should be aware of before using it in production.

Issue | Why it matters
Format check uses continue-on-error: true | Formatting issues won't stop the pipeline.
State lock manually deleted | Can cause state corruption if another operation still runs.
Destroy has no Plan review | You don't get to inspect a saved destroy plan before approval.
Apply uses an uploaded plan | Good practice, but the plan artifact should be protected and tied to the exact commit.
AWS access keys | Consider using GitHub OIDC instead of long-lived AWS keys.

One particularly important issue:

Your Apply job currently has:

yaml

needs: plan

But your Plan job runs for pull requests too.

The Apply condition prevents PRs from applying, which is good.

However, you should also make sure that the saved plan and the code being applied come from the same commit, especially when workflows overlap or wait for approval.

Also, your manual apply option currently does not automatically trigger Apply after a manual plan selection. Selecting plan only runs the Plan job.

12. Quick knowledge check

Let's see if you understand the workflow. 😊

Terraform workflow quiz

0/4 answered

1. Someone creates a PR to main and changes envs/dev/main.tf. What happens?

Terraform Plan only

Terraform Apply automatically

Terraform Destroy

2. Someone merges a Terraform change into main. What happens?

Destroy immediately

Plan → Approval → Apply

Only Terraform Validate

3. What is the purpose of -out=tfplan?

Deletes the Terraform state

Saves the generated plan for later application

Creates an AWS backup

4. What must you enter to enable the Destroy job?

apply

yes

destroy

 Check my answers

My suggestion: Before making changes to this workflow, make sure you understand these four Terraform commands especially well:

- terraform init – Prepare Terraform.
- terraform validate – Check configuration.
- terraform plan – Preview infrastructure changes.
- terraform apply – Execute infrastructure changes.

Once you understand these four commands, the entire GitHub Actions workflow becomes much easier to understand.
