#!/bin/bash
# Checks the workflow files themselves (no network):
#  - every action is pinned to an exact commit, never a tag that can be moved;
#  - the website is deployed only by hand or by the release, never by a push, so it can't describe
#    a version that Download doesn't serve yet;
#  - the release starts that deploy after publishing, for full releases only.
# Runs in CI. Needs ruby (on GitHub's macOS and Linux runners, and on every Mac).
# Usage: scripts/test-workflows.sh [folder with the workflow files]
set -uo pipefail
cd "$(dirname "$0")/.."
DIR="${1:-.github/workflows}"

ruby - "$DIR" <<'RUBY'
require "yaml"
dir = ARGV[0]
$failed = 0; $cases = 0
def check(name, ok)
  $cases += 1
  if ok then puts "ok: #{name}" else warn "FAILED: #{name}"; $failed += 1 end
end
def load(path)
  text = File.read(path)
  begin YAML.safe_load(text, aliases: true) rescue YAML.load(text) end
end
# YAML reads the key "on" as the value true.
def triggers(doc)
  t = doc.key?("on") ? doc["on"] : doc[true]
  case t when Hash then t.keys.map(&:to_s) when Array then t.map(&:to_s) else [t.to_s] end
end

files = Dir[File.join(dir, "*.yml")].sort + Dir[File.join(dir, "*.yaml")].sort
check "found the workflow files", files.length >= 3
docs = {}
files.each { |f| docs[File.basename(f)] = load(f) }

# 1. Every action is pinned to a full commit ID.
uses = []
docs.each do |name, doc|
  (doc["jobs"] || {}).each do |job, body|
    uses << [name, job, body["uses"]] if body["uses"]
    (body["steps"] || []).each { |s| uses << [name, job, s["uses"]] if s["uses"] }
  end
end
check "found the actions in use", uses.length >= 8
uses.each do |name, job, u|
  check "#{name} (#{job}): #{u.split("@").first} is pinned to a commit", u.start_with?("./") || u.match?(/\A[\w.-]+\/[\w.\/-]+@[0-9a-f]{40}\z/)
end

# 2. The website deploy: started by hand or by the release, never by a push.
pages = docs["pages.yml"] || {}
check "pages.yml: only a manual start (the release starts it the same way)", triggers(pages) == ["workflow_dispatch"]
inputs = ((pages.key?("on") ? pages["on"] : pages[true]) || {}).dig("workflow_dispatch", "inputs") || {}
check "pages.yml: takes the tag to deploy", inputs.key?("ref")
psteps = (pages["jobs"] || {}).values.flat_map { |j| j["steps"] || [] }
checkout = psteps.find { |s| s["uses"].to_s.start_with?("actions/checkout@") } || {}
check "pages.yml: checks out the tag it was given", checkout.dig("with", "ref").to_s.include?("inputs.ref")
check "pages.yml: publishes the site folder", psteps.any? { |s| s["uses"].to_s.start_with?("actions/upload-pages-artifact@") && s.dig("with", "path") == "site" }

# 3. The release starts the website deploy after publishing, for full releases only.
release = docs["release.yml"] || {}
starters = (release["jobs"] || {}).select { |_, j| (j["steps"] || []).any? { |s| s["run"].to_s.include?("gh workflow run pages.yml") } }
check "release.yml: exactly one job starts the website deploy", starters.length == 1
job = starters.values.first || {}
run = (job["steps"] || []).map { |s| s["run"].to_s }.find { |r| r.include?("gh workflow run pages.yml") }.to_s
cond = job["if"].to_s
check "release.yml: the deploy waits for the release to be published", Array(job["needs"]).include?("publish")
check "release.yml: the deploy never runs in a dry run", cond.include?("github.event_name == 'push'")
check "release.yml: the deploy is skipped for pre-releases", cond.include?("!contains(needs.build.outputs.version, '-')")
check "release.yml: the deploy runs on main (the only branch allowed to deploy)", run.include?("--ref main")
check "release.yml: the deploy is given the release's tag", run.match?(/-f ref="\$GITHUB_REF_NAME"/)
check "release.yml: the job may start workflows, and nothing more", job["permissions"] == { "actions" => "write" }
check "release.yml: every other job is as before", (release["jobs"] || {}).keys.sort == (%w[build cask publish tap-token] + starters.keys).sort

if $failed > 0 then warn "workflow test: #{$failed} of #{$cases} checks FAILED"; exit 1 end
puts "workflows: #{$cases} checks OK"
RUBY
