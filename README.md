<p align="center"><img src="assets/banner.svg" alt="AWS CLI: The Investor Audit Report" width="100%"></p>

| | |
|-|-|
| **Time** | 75-90 min |
| **Cost** | free |
| **You need** | An AWS account with an administrator user (from the IAM lab), the AWS CLI v2 and Python 3 |

> [!TIP]
> **Read this the day before:** [`before.pdf`](before.pdf) is one page with the problem, the steps, the key ideas and the traps of this lab. It takes five minutes.

## How this lab works

1. **Fork** this repository to your own GitHub account (button at the top right).
2. Clone **your fork** in your Ubuntu environment (WSL on Windows, your OrbStack machine on Mac).
3. Read the lab below (the same text is in [`LAB.md`](LAB.md)) and follow the mission. A word in angle brackets in a command, like `<handle>` or `<id>`, is a placeholder: replace it, brackets included, with your own value.
4. Answer the questions in [`SUBMISSION.md`](SUBMISSION.md). Where a question asks for output, paste it in a code block. No screenshots needed.
5. Commit and push. Open the **Actions** tab of your fork (click *I understand my workflows, go ahead and enable them* the first time). The **Lab check** shows what is still missing.
6. When the check is green, **submit the URL of your fork** in the course platform.

> [!NOTE]
> The check only looks at your answers and any files the lab asks you to commit. Your instructor reads your work and may ask you to explain any line.

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

**In short:** investors ask four questions about the company's AWS account. Instead of clicking through forty console pages, you answer them with the AWS command line, and you complete a small script that answers them again any time.

| You start with | You finish with |
|----------------|-----------------|
| the AWS CLI and your admin user from the IAM lab | an `audit.sh` that prints who can log in, who lacks MFA, what runs where and which buckets are exposed, a short Python version, and a green `verify.sh` |

## 🎬 The situation

<p align="center"><img src="assets/gifs/situation.gif?v=42ad94b2" width="300" alt="A script answering four account questions in a terminal"></p>

Investors sent a questionnaire, due tomorrow morning: Who can log in? Is anyone without MFA? What is running, and where? Are any storage buckets exposed to the internet? You could take forty screenshots. You will write a script instead, so the answers can be checked again next quarter.

> [!IMPORTANT]
> **Your mission**
> - Install and configure the AWS CLI v2 with a **named profile**
> - Learn the CLI's output formats, `--query` (JMESPath), pagination and `--dry-run`
> - Complete `audit.sh`: an account inventory report in a fixed format
> - Handle the failure every real audit script meets: an API call that **errors** for some resources
> - Do one of the same calls in Python with **boto3**

**Time:** 75-90 min | **Cost:** free (read-only calls) | **You need:** an AWS account with the admin user from the IAM lab, AWS CLI v2, Python 3. The tests use a **practice mode**, so you can finish the scripting part even without the account.

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 0 - Set the scene

Fork this repository and clone your fork in your Ubuntu environment. The **AWS CLI** is the program `aws`: every console click has a command. Install version 2 (these lines work on both Intel and ARM machines; the official page is `docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html`):

```bash
sudo apt install -y unzip curl
curl "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m).zip" -o awscliv2.zip
unzip -q awscliv2.zip && sudo ./aws/install
aws --version
```

**You should see** a line starting with `aws-cli/2.`. (If `aws` is "not found", close and reopen the terminal.)

You will also need an access key for a **practice** IAM user with administrator access. Everyone in the course shares one AWS account, so every name you create carries your **handle**: your own IAM user name, lowercase, up to 14 characters (for example `maria-silva`). Wherever this page says `<handle>`, use it, and never touch something that carries someone else's. In the console create the user `cli-admin-<handle>` (IAM -> Users), tag it `student = <handle>`, attach `AdministratorAccess`, and under **Security credentials** create an access key for the "Command Line Interface" use case. You will delete this key at the end of the lab.

> The checker works out your handle from your IAM user name. If it picks a different one, or you want another, run `export LAB_STUDENT=myhandle` and use that everywhere.

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 1 - Recon: who am I?

<p align="center"><img src="assets/gifs/recon.gif?v=f3c6cdc1" width="300" alt="Animation: aws sts get-caller-identity"></p>

A **profile** is a named set of credentials, so you can have several accounts side by side. `aws configure` asks four questions; answer with the access key ID and secret of `cli-admin-<handle>`, a region such as `eu-west-1`, and `json` for the output format:

```bash
aws configure --profile clippy
aws sts get-caller-identity --profile clippy
```

**You should see** a JSON answer with your `UserId`, `Account` (12 digits) and `Arn`. That is the CLI saying "this is who I am logged in as". If you see `InvalidClientTokenId`, a key was pasted wrongly: run `aws configure --profile clippy` again.

1. Open `~/.aws/credentials` and `~/.aws/config`. What goes in each file? Which of the two should never be shared?
2. What does `get-caller-identity` return? Compare the `Arn` with the user in the console.
3. Run `aws sts get-caller-identity` **without** the profile. What happens? Then run `export AWS_PROFILE=clippy` and again. Finally try `AWS_ACCESS_KEY_ID=bad AWS_SECRET_ACCESS_KEY=bad aws sts get-caller-identity`. Which credentials won each time?

> [!NOTE]
> **Predict** The CLI looks for credentials in a fixed order: command-line flags, environment variables, config files, then container or instance roles. In which order do you think? Check the documentation page "Configuration and credential file settings" and compare.

> [!NOTE]
> **Think** A long-lived access key on your laptop is a secret that does not expire. What happens if the laptop is stolen, or the key is pasted into a public repository? Name two alternatives you could use instead (hint: IAM Identity Center / `aws sso login`, and roles with `aws sts assume-role`).

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 2 - Learn the CLI's language

Every `aws` command has the same shape: `aws SERVICE ACTION [options]`, for example `aws iam list-users`. Three options make the output useful:

- `--output json|table|text`: how the answer is printed;
- `--query '...'`: keep only part of the answer. `Users[].UserName` reads "from `Users`, take **every** item (`[]`), and keep its `UserName`". The language is called JMESPath;
- `--profile clippy`: which credentials to use.

Try each command below, read the result, and change it:

```bash
aws ec2 describe-regions --output table --profile clippy
aws ec2 describe-regions --output text --query 'Regions[].RegionName' --profile clippy
aws iam list-users --query 'Users[].[UserName,CreateDate]' --output table --profile clippy
aws s3api list-buckets --query 'Buckets[?starts_with(Name, `clippy`)].Name' --profile clippy
AMI=$(aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --region us-east-1 --query Parameter.Value --output text --profile clippy)
aws ec2 run-instances --dry-run --image-id "$AMI" --instance-type t3.micro --region us-east-1 --profile clippy
```

The first two list the regions, as a table and as bare names. The third lists the IAM users with their creation dates. The fourth keeps only the buckets whose name starts with `clippy`. The last two ask AWS to launch a server in "pretend" mode (`--dry-run`): it checks that you are allowed to, without creating anything.

1. What does `--query` do, and why is it better than piping JSON into `grep`? Write the JMESPath for "the names of all buckets whose name contains `finance`".
2. Compare `--output json`, `table` and `text`. Which one would you feed into a shell `for` loop and why? Which one is dangerous when a value can contain spaces or tabs?
3. What does `--dry-run` do on the `run-instances` call above? The first line fetches the ID of the latest Amazon Linux AMI from a public SSM parameter (a handy trick). Read the error carefully: it is called `DryRunOperation`. Does it mean the call would have worked or failed? Now repeat the call with a made-up ID like `ami-12345678`: which error do you get instead, and what does that teach you about the order in which AWS checks things?
4. A command like `aws s3api list-objects-v2 --bucket x` returns at most 1000 items. How does the CLI handle more (pagination)? Look for `--max-items`, `--page-size` and `--no-paginate`.

<details>
<summary>Show the answers</summary>

1. `--query` filters the answer on the AWS side of the call, as structured data, so it keeps working when the JSON layout changes spacing; `grep` works on text lines and breaks easily. For finance: `` Buckets[?contains(Name, `finance`)].Name `` (the backticks mark a literal text).
2. `text` is the easiest for a shell `for` loop (one value per line, or tab-separated); it is also the dangerous one when a value contains spaces or tabs, because the shell cuts it into pieces (the lesson from Day 4). `json` is the safe choice for programs, `table` is for reading.
3. `DryRunOperation` means "**yes, this would have worked**": you have the permission and the request is valid, only the dry run stopped it. With a made-up AMI the error is `InvalidAMIID...` instead, which shows AWS validates the request **before** it checks whether you may do it.
4. The CLI pages automatically: it fetches all pages and joins them. `--max-items` stops after N results, `--page-size` changes how many it asks for per call, `--no-paginate` gets only the first page.

</details>

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 3 - Build audit.sh

`audit.sh` is already in the repository. Open it with `nano audit.sh` (`Ctrl+O`, `Enter` saves, `Ctrl+X` closes) and read it. The plumbing and the first three lines of the report (`ACCOUNT`, `CALLER`, `REGIONS_ENABLED`) are done as examples. **Your job is the three `TODO` blocks**: running instances, buckets, users without MFA. Each loop and each AWS command is already written; you add the small `if` that decides what to print. Try it after each block, without AWS (see "Practice mode" below; first run `sudo apt install -y python3-jmespath`, which the fake `aws` needs):

```bash
PATH="$PWD/tests/bin:$PATH" ./audit.sh
```

When it is finished, `./audit.sh [PROFILE]` prints **exactly** this format (one fact per line):

```text
ACCOUNT 111122223333
CALLER arn:aws:iam::111122223333:user/cli-admin
REGIONS_ENABLED 6
RUNNING_INSTANCES eu-west-1 2
RUNNING_INSTANCES us-east-1 1
BUCKET clippy-assets BLOCK_PUBLIC_ACCESS no
BUCKET clippy-finance BLOCK_PUBLIC_ACCESS yes
BUCKET clippy-uploads BLOCK_PUBLIC_ACCESS yes
BUCKET old-demo-site BLOCK_PUBLIC_ACCESS no
USERS_WITHOUT_MFA priya,sam-intern
```

Rules:

- `ACCOUNT` and `CALLER` come from `sts get-caller-identity`.
- `REGIONS_ENABLED` is the number of regions from `ec2 describe-regions`.
- `RUNNING_INSTANCES region count` appears **only for regions with at least one running instance**, in region-name order. (Loop over regions; use `--filters Name=instance-state-name,Values=running`.)
- `BUCKET name BLOCK_PUBLIC_ACCESS yes|no`, sorted by bucket name. It is `yes` only if all four settings of `s3api get-public-access-block` are `True`. A bucket with **no configuration at all** makes that command fail with an error: report it as `no`, do not crash.
- `USERS_WITHOUT_MFA` lists, alphabetically and comma-separated, the IAM users with no MFA device (`iam list-mfa-devices`), or the word `none`.
- An optional argument is the profile name; without it, use the default credentials.

In an account with many Regions and buckets the real run can take a minute or two, because it makes one call per Region, bucket and user. That is normal.

> [!WARNING]
> **Break it** (optional, the practice mode already tests this) Run it against a bucket you create in your own account **without** a Block Public Access configuration (name it `clippy-audit-test-<handle>`, S3 console -> bucket -> Permissions -> untick, only while testing, and delete it afterwards), or read what `set -e` does when `get-public-access-block` returns exit code 254. What does your script do the first time it meets that error? Make it survive, and write a sentence on why "no configuration" is itself a finding.

### Practice mode (no AWS needed)

`./verify.sh` runs your script against a **fake** `aws` in `tests/bin/` with two made-up accounts, one of them with an unconfigured bucket. You can run your script the same way yourself:

```bash
PATH="$PWD/tests/bin:$PATH" ./audit.sh
```

It needs `python3-jmespath` (`sudo apt install python3-jmespath`). The expected output for the first fake account is in `tests/expected-account1.txt`.

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 4 - The real thing

Run `./audit.sh clippy` against your own account. Compare the output with what you know. Anything you did not expect? An old bucket, a region with a forgotten instance, a user without MFA (hello, `sam-intern`)? Keep the output for your submission.

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 5 - The same question in Python (boto3)

`whoami.py` is in the repository with the `sts` client already created. Open it with `nano whoami.py` and add the two missing parts: call `sts.get_caller_identity()`, and print the account and the ARN from its answer. Install with `pip install boto3` (or `sudo apt install python3-boto3`). Run it with `AWS_PROFILE=clippy python3 whoami.py`.

> [!NOTE]
> **Think** boto3 found your credentials without you writing them in the script. Where did it look? What would you have to change to run the same script in GitHub Actions or on an EC2 instance, with no access keys at all?

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 6 - Prove it, then close the door

<p align="center"><img src="assets/gifs/verify.gif?v=d0f981c9" width="300" alt="A terminal running the lab&#x27;s verify script and printing PASS lines, ending with ALL CHECKS PASSED"></p>

```bash
./verify.sh
```

Finally, **deactivate and delete the access key** you created for `cli-admin-<handle>` (IAM -> Users -> `cli-admin-<handle>` -> Security credentials), then delete the user if you do not need it. A key that was only needed for a lab should not outlive the lab.

<!-- teardown:start (generated by labs.py, do not edit) -->
## Tear down (mandatory)

<p align="center"><img src="assets/gifs/teardown.gif?v=a7f90f9c" width="300" alt="A terminal running the teardown proof and printing TEARDOWN VERIFIED"></p>

Resources left behind cost money, keep doors open and pollute the next lab. Removing what you created is part of the job, so it is part of the submission: **you must prove it is gone**.

Do this **last**, after you have pasted your `verify` output into `SUBMISSION.md` (once you tear down, the lab can no longer be verified).

1. Delete the access key of `cli-admin-<handle>` in the console (IAM -> Users -> `cli-admin-<handle>` -> Security credentials), then delete the user if you do not need it. If you created a test bucket, name it `clippy-audit-test-<handle>` and delete it.
2. Remove the `[clippy]` profile from `~/.aws/credentials` and `[profile clippy]` from `~/.aws/config`, and `unset AWS_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY` in your shell.
3. Run the check with your **normal admin** credentials (default profile, SSO or CloudShell), not with the profile you just deleted.

Then run the proof:

```bash
./teardown-check.sh
```

It prints a list of checks and must end with **TEARDOWN VERIFIED**. If it reports leftovers, remove them and run it again. Paste the full output in your submission.
<!-- teardown:end -->

<!-- submission:start (generated by labs.py, do not edit) -->
## 📬 Submission

Answer the questions in `SUBMISSION.md` in **your fork** (paste output in code blocks where asked), push, then submit the **URL of your fork**.

**Files to commit**

- `audit.sh` and `whoami.py`: your two scripts, committed to the repo

**Questions to answer**

1. Paste the output of `aws sts get-caller-identity` for your configured profile. Which credentials is the CLI using and in which order does it look for them (flags, environment, profile, instance role)?
2. Paste the report `./audit.sh` produced against your real account. Did it find anything that surprised you?
3. Paste the output of `./verify.sh`. It must end with **ALL CHECKS PASSED**.
4. **Tear down.** Paste the output of `./teardown-check.sh`. It must end with **TEARDOWN VERIFIED**.
<!-- submission:end -->
