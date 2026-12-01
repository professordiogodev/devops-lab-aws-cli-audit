#!/usr/bin/env bash
# audit.sh: answers the investors' questions about an AWS account.   Usage: ./audit.sh [PROFILE]
# The plumbing and the first three lines (ACCOUNT, CALLER, REGIONS_ENABLED) are done as examples.
# Your job: the three TODO blocks (Part 3 of the lab). Try it any time, without AWS:
#   PATH="$PWD/tests/bin:$PATH" ./audit.sh
set -euo pipefail

# ---------- Done for you: the optional profile, and a helper "a" that runs aws with it ----------
profile_args=()
[ $# -ge 1 ] && profile_args=(--profile "$1")
a() { aws ${profile_args[@]+"${profile_args[@]}"} "$@"; }   # use   a s3api list-buckets ...   instead of   aws ...

# ---------- Example: who am I? (--query picks one field of the answer, --output text prints it plainly) ----------
echo "ACCOUNT $(a sts get-caller-identity --query Account --output text)"
echo "CALLER $(a sts get-caller-identity --query Arn --output text)"

# ---------- Example: the enabled regions, one per line, sorted ----------
regions=$(a ec2 describe-regions --query 'Regions[].RegionName' --output text | tr '\t' '\n' | sort)
echo "REGIONS_ENABLED $(echo "$regions" | wc -l | tr -d ' ')"

# ---------- TODO 1: running instances per region ----------
# For each region, n is the number of running instances there (done). Print the line ONLY when n > 0:
#   RUNNING_INSTANCES <region> <n>
for r in $regions; do
  n=$(a ec2 describe-instances --region "$r" --filters Name=instance-state-name,Values=running \
        --query 'length(Reservations[].Instances[])' --output text)
  : # TODO: replace this line:  if n is greater than 0 ([ "$n" -gt 0 ]), echo the line
done

# ---------- TODO 2: is each bucket protected by Block Public Access? ----------
# For each bucket, sorted by name, print  BUCKET <name> BLOCK_PUBLIC_ACCESS yes   or   ... no
# "yes" only when all four settings are True. The command below prints them as  True<TAB>True<TAB>True<TAB>True.
# CAREFUL: for a bucket with NO configuration at all, the command FAILS. Because of set -e, a failing
# command stops the whole script, unless it is the condition of an "if". So use this shape:
#   if cfg=$(the command 2>/dev/null) && [ "$cfg" = "$all_true" ]; then echo yes...; else echo no...; fi
all_true=$(printf 'True\tTrue\tTrue\tTrue')
for b in $(a s3api list-buckets --query 'Buckets[].Name' --output text | tr '\t' '\n' | sort); do
  # the command:  a s3api get-public-access-block --bucket "$b" \
  #   --query 'PublicAccessBlockConfiguration.[BlockPublicAcls,IgnorePublicAcls,BlockPublicPolicy,RestrictPublicBuckets]' --output text
  : # TODO: replace this line with the if/else above
done

# ---------- TODO 3: the users without MFA ----------
# For each user, m is the number of MFA devices (done). When m is 0, add the user to the list "nomfa":
#   nomfa+=("$u")
nomfa=()
for u in $(a iam list-users --query 'Users[].UserName' --output text | tr '\t' '\n' | sort); do
  m=$(a iam list-mfa-devices --user-name "$u" --query 'length(MFADevices)' --output text)
  : # TODO: replace this line:  if m is 0 ([ "$m" -eq 0 ]), add "$u" to nomfa
done
# Done for you: print the list with commas, or "none".
if [ ${#nomfa[@]} -eq 0 ]; then echo "USERS_WITHOUT_MFA none"; else (IFS=,; echo "USERS_WITHOUT_MFA ${nomfa[*]}"); fi
