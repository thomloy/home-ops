#!/usr/bin/env bash
# Unit tests of the Prometheus rules kept in ../app (promtool test rules).
#
# Nothing in this directory is applied to the cluster: Flux only builds
# ../app, through the kustomization.yaml that lists its resources.
#
# Usage: run.sh            (needs yq, and podman or docker for promtool)
#        PROMTOOL=/path/to/promtool run.sh
#
# promtool reads plain Prometheus rule files, so the groups are first taken
# out of the PrometheusRule manifest (its .spec). The rules use no Flux
# variable, hence no substitution step.

set -euo pipefail

# Keep in step with the Prometheus the cluster runs.
PROMETHEUS_IMAGE="${PROMETHEUS_IMAGE:-quay.io/prometheus/prometheus:v3.17.0}"

tests_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
app_dir="${tests_dir}/../app"

work_dir=$(mktemp -d)
trap 'rm -rf "${work_dir}"' EXIT
# The container user is not the owner of this directory.
chmod 0755 "${work_dir}"

yq '.spec' "${app_dir}/prometheusrule-claude-usage.yaml" > "${work_dir}/claude-usage.rules.yaml"
cp "${tests_dir}"/*.test.yaml "${work_dir}/"
chmod 0644 "${work_dir}"/*

tests=()
for file in "${work_dir}"/*.test.yaml; do
    tests+=("$(basename "${file}")")
done

if [[ -n "${PROMTOOL:-}" ]]; then
    cd "${work_dir}"
    "${PROMTOOL}" check rules claude-usage.rules.yaml
    "${PROMTOOL}" test rules "${tests[@]}"
    exit 0
fi

engine=$(command -v podman || command -v docker) || {
    echo "podman or docker is required (or set PROMTOOL)" >&2
    exit 1
}
run_promtool() {
    "${engine}" run --rm --network none --volume "${work_dir}:/work:ro" --workdir /work \
        --entrypoint /bin/promtool "${PROMETHEUS_IMAGE}" "$@"
}
run_promtool check rules claude-usage.rules.yaml
run_promtool test rules "${tests[@]}"
