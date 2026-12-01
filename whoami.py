"""whoami.py: the same "who am I?" question as audit.sh, in Python with boto3.

Run it with:  AWS_PROFILE=clippy python3 whoami.py
Part 5 of the lab gives you the name of the function to call.
"""
import boto3

sts = boto3.client("sts")  # done for you: a client for the STS service

# TODO: call the STS function that tells you who you are (Part 5 of the lab), and keep its answer:
#   ident = sts.<the function>()
# ident is a dict. Then print its "Account" and its "Arn", for example:
#   print("Account:", ident["Account"])
