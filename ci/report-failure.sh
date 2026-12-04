#!/bin/sh
# Reports a failed build: comments on the open issue labelled build-failure,
# or opens one when there is none. Needs GH_TOKEN with issues: write and the
# standard GITHUB_* variables of a workflow run.
# Usage: sh ci/report-failure.sh
# Exit status: 0 reported, 1 failure.
set -eu

label=build-failure
repo=$GITHUB_REPOSITORY
run_url=$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID
body="The image build failed: $run_url (event \`$GITHUB_EVENT_NAME\`, ref \`$GITHUB_REF\`, attempt $GITHUB_RUN_ATTEMPT). The published tags were not changed."

gh label create "$label" --repo "$repo" --color B60205 \
  --description "The image build, test or publish workflow failed" --force
number=$(gh issue list --repo "$repo" --label "$label" --state open --limit 1 \
  --json number --jq '.[0].number // empty')
if [ -n "$number" ]; then
  gh issue comment "$number" --repo "$repo" --body "$body"
else
  gh issue create --repo "$repo" --label "$label" --title "Image build failed" --body "$body"
fi
