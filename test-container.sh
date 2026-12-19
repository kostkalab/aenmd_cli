#!/usr/bin/env bash
set -euo pipefail

mode=${1:-}
if [[ $# -gt 1 || ( -n "$mode" && "$mode" != --extended && "$mode" != --all-variants && "$mode" != --annotations ) ]]; then
    printf 'Usage: %s [--extended | --all-variants | --annotations]\n' "$0" >&2
    exit 2
fi

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
fixture="$repo/../aenmd/inst/extdata/clinvar_20221211_noinfo_sample1k.vcf.gz"
if [[ ! -r "$fixture" ]]; then
    printf 'Cannot read the ClinVar fixture at %s\n' "$fixture" >&2
    exit 1
fi

work=$(mktemp -d)
printf 'Test outputs: %s\n' "$work"

# SHA-256 of the sorted VCF records from the native aenmd 0.4.0 run.
expected=91b20f1babfc63b49f4bc32861e551ecd19b5e486d23bc18902e1809dcede6ba
run_as="${SUDO_UID:-$(id -u)}:${SUDO_GID:-$(id -g)}"
container_user=(--user "$run_as")
if (( EUID == 0 )); then
    chown "$run_as" "$work"
else
    container_user+=(--userns=keep-id)
fi

check_image() {
    local tag=$1
    local bioc_version=$2
    local image="localhost/aenmd_cli:$tag"
    local input

    podman run --rm "$image" --help >/dev/null
    podman run --rm --entrypoint Rscript "$image" -e '
        stopifnot(
            packageVersion("aenmd") == "0.4.0",
            packageVersion("aenmd.data.ensdb.v105") == "0.3.2",
            BiocManager::version() == commandArgs(trailingOnly = TRUE)[1]
        )
    ' "$bioc_version"

    podman run --rm "${container_user[@]}" -e HOME=/tmp -v "$work:/vcf:Z" "$image" \
        -i /vcf/clinvar.vcf.gz -o "/vcf/$tag.vcf"
    awk '!/^#/' "$work/$tag.vcf" | LC_ALL=C sort > "$work/$tag.records"
    test "$(wc -l < "$work/$tag.records")" -eq 70
    printf '%s  %s\n' "$expected" "$work/$tag.records" | sha256sum -c -

    for input in empty filtered; do
        podman run --rm "${container_user[@]}" -e HOME=/tmp -v "$work:/vcf:Z" "$image" \
            -i "/vcf/$input.vcf" -o "/vcf/$tag-$input.vcf"
        test ! -e "$work/$tag-$input.vcf"
    done

    printf '%s passed\n' "$image"
}

check_extended() {
    local image=localhost/aenmd_cli:v0.4.0
    local mixed="$work/mixed"
    local input
    podman image exists "$image"
    mkdir "$mixed" "$work/wrapper"
    if (( EUID == 0 )); then
        chown "$run_as" "$mixed"
    fi

    # A deletion and an insertion that share transcript ENST00000452508.
    gzip -dc "$fixture" | awk -F '\t' \
        '/^#/ || ($1 == 11 && ($2 == 108248943 || $2 == 108250896))' > "$mixed/batch.vcf"
    awk '!/^#/ { n++ } END { exit (n != 2) }' "$mixed/batch.vcf"
    for input in 108248943 108250896; do
        awk -F '\t' -v pos="$input" '/^#/ || $2 == pos' "$mixed/batch.vcf" > "$mixed/$input.vcf"
    done
    cp "$mixed/batch.vcf" "$work/wrapper/input.vcf"

    for input in batch 108248943 108250896; do
        podman run --rm "${container_user[@]}" -e HOME=/tmp -v "$mixed:/vcf:Z" "$image" \
            -i "/vcf/$input.vcf" -o "/vcf/$input-out.vcf"
    done
    awk '!/^#/' "$mixed/batch-out.vcf" | LC_ALL=C sort > "$work/batch.records"
    awk '!/^#/' "$mixed/108248943-out.vcf" "$mixed/108250896-out.vcf" |
        LC_ALL=C sort > "$work/single.records"
    diff -u "$work/batch.records" "$work/single.records"
    printf '%s  %s\n' e60e9c3edfc57d7f6a9cdeb219737ea488cb8c9a21d29077a1ce7f16ca0a8ab4 \
        "$work/batch.records" | sha256sum -c -
    printf 'Mixed-indel comparison passed\n'

    # Use the tests bundled with the source tarball used to build this image.
    tar -xzf "$repo/dat/aenmd_0.4.0.tar.gz" -C "$work" aenmd/tests/testthat
    podman run --rm "${container_user[@]}" -e HOME=/tmp \
        -v "$work/aenmd/tests/testthat:/tests:ro,Z" --entrypoint Rscript "$image" --vanilla -e '
        stopifnot(packageVersion("aenmd") == "0.4.0", BiocManager::version() == "3.24")
        if (!requireNamespace("testthat", quietly = TRUE) ||
            packageVersion("testthat") < "3.1.7") {
            test_library <- tempfile("test-library-")
            dir.create(test_library)
            install.packages("testthat", lib = test_library, repos = "https://cloud.r-project.org")
            .libPaths(c(test_library, .libPaths()))
        }
        stopifnot(packageVersion("testthat") >= "3.1.7")
        testthat::test_dir("/tests", reporter = "summary", package = "aenmd",
                           load_package = "installed", stop_on_failure = TRUE)
    '
    printf 'Package regression suite passed\n'

    AENMD_CLI_IMAGE="$image" "$repo/src/run_aenmd_cli.sh" -p \
        -i "$work/wrapper/input.vcf" -o "$work/wrapper/output.vcf"
    awk '!/^#/' "$work/wrapper/output.vcf" | LC_ALL=C sort > "$work/wrapper.records"
    diff -u "$work/batch.records" "$work/wrapper.records"
    printf 'Container wrapper passed\n'
}

check_annotations() {
    local image=${AENMD_CLI_IMAGE:-localhost/aenmd_cli:v0.4.1}
    local provider
    local -a run=(podman run --rm "${container_user[@]}" -e HOME=/tmp -v "$work:/vcf:Z" "$image")
    if ! podman image exists "$image"; then
        printf 'Podman could not find %s. Build or tag it using the same Podman account that runs this test.\n' "$image" >&2
        return 1
    fi
    cp "$fixture" "$work/clinvar.vcf.gz"
    printf '##fileformat=VCFv4.2\n##reference=GRCm39\n#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\n10\t3209315\t.\tG\tC\t.\tPASS\t.\n' \
        > "$work/mouse.vcf"

    "${run[@]}" -i /vcf/clinvar.vcf.gz -o /vcf/default.vcf
    "${run[@]}" -a aenmd.data.gencode.v50 -i /vcf/clinvar.vcf.gz -o /vcf/v50.vcf
    grep -F 'with aenmd.data.gencode.v50, version:' "$work/default.vcf" >/dev/null
    awk '!/^#/ { count++ } END { exit (count != 91) }' "$work/default.vcf"
    diff -u "$work/default.vcf" "$work/v50.vcf"

    "${run[@]}" -a aenmd.data.ensdb.v105 -i /vcf/clinvar.vcf.gz -o /vcf/ensdb.vcf
    grep -F 'with aenmd.data.ensdb.v105, version:' "$work/ensdb.vcf" >/dev/null
    awk '!/^#/' "$work/ensdb.vcf" | LC_ALL=C sort > "$work/ensdb.records"
    printf '%s  %s\n' "$expected" "$work/ensdb.records" | sha256sum -c -

    for provider in aenmd.data.gencode.m33.grcm39 aenmd.data.gencode.m39; do
        "${run[@]}" --annotation "$provider" -i /vcf/mouse.vcf -o "/vcf/$provider.vcf"
        grep -F "with $provider, version:" "$work/$provider.vcf" >/dev/null
        grep -F 'ENSMUST00000170893.3|1:1:0:0:0:0' "$work/$provider.vcf" >/dev/null
    done

    if "${run[@]}" -a no.such.annotation.provider -i /vcf/mouse.vcf -o /vcf/invalid.vcf \
        > "$work/invalid.log" 2>&1; then
        printf 'Expected an unavailable annotation package to fail\n' >&2
        return 1
    fi
    grep -F 'Cannot load annotation package' "$work/invalid.log" >/dev/null
    test ! -e "$work/invalid.vcf"

    AENMD_CLI_IMAGE="$image" "$repo/src/run_aenmd_cli.sh" -p -a aenmd.data.gencode.m39 \
        -i "$work/mouse.vcf" -o "$work/wrapper-m39.vcf"
    diff -u "$work/aenmd.data.gencode.m39.vcf" "$work/wrapper-m39.vcf"
    printf 'Annotation selection and default passed\n'
}

if [[ "$mode" == --annotations ]]; then
    check_annotations
elif [[ "$mode" == --all-variants ]]; then
    image=localhost/aenmd_cli:v0.4.0
    podman image exists "$image"
    cp "$fixture" "$work/clinvar.vcf.gz"
    cp "$repo/test-clinvar-batching.R" "$work/"
    podman run --rm "${container_user[@]}" -e HOME=/tmp -v "$work:/tests:ro,Z" \
        --entrypoint Rscript "$image" --vanilla /tests/test-clinvar-batching.R /tests/clinvar.vcf.gz
elif [[ "$mode" == --extended ]]; then
    check_extended
else
    cp "$fixture" "$work/clinvar.vcf.gz"
    gzip -dc "$fixture" | awk -F '\t' '/^#/' > "$work/empty.vcf"
    gzip -dc "$fixture" | awk -F '\t' '/^#/ || $3 == "1465721"' > "$work/filtered.vcf"
    awk '!/^#/ { n++ } END { exit (n != 1) }' "$work/filtered.vcf"
    check_image v0.4.0-bioc317 3.17
    check_image v0.4.0 3.24
fi
