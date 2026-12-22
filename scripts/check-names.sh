#!/usr/bin/env bash
# Fails if a Terraform name says nothing about what it names (docs/architecture.md, section 4).
# tflint already checks the format (snake_case); this checks the words.
# Used by CI and runnable locally in Git Bash.
set -euo pipefail

cd "$(dirname "$0")/.."

mapfile -t files < <(find terraform -name '*.tf' -not -path '*/.terraform/*' | sort)

awk '
  BEGIN {
    n = split("this that main default name example sample test foo bar temp tmp my new resource item object thing", words, " ")
    for (i = 1; i <= n; i++) banned[words[i]] = 1
  }

  function fail(why) {
    printf "%s:%d: %s\n", FILENAME, FNR, why
    bad = 1
  }

  function check(kind, label) {
    if (label in banned) fail(kind " \"" label "\" says nothing about its purpose")
  }

  FNR == 1 { in_locals = 0 }

  /^(resource|data|ephemeral) "/ {
    split($0, part, "\"")
    check(part[2], part[4])
    if (part[4] == "current" && part[2] !~ /^aws_(caller_identity|region|partition|elb_service_account)$/)
      fail(part[2] " \"current\" is only for the account, region and partition lookups")
    if (part[2] == "aws_iam_policy_document" && part[4] ~ /assume/)
      fail("trust policy documents are named <role>_trust")
  }

  /^(module|variable|output) "/ {
    split($0, part, "\"")
    split($0, word, " ")
    check(word[1], part[2])
  }

  /^locals \{/ { in_locals = 1; next }
  /^\}/ { in_locals = 0 }
  in_locals && /^  [a-z_0-9]+ *=/ { check("local", $1) }

  END { exit bad }
' "${files[@]}"

echo "ok  every Terraform name states its purpose"
