#!/usr/bin/env bash
set -euo pipefail

cd "${GITHUB_WORKSPACE:?}"
GPU_SHA=${GPU_SHA:?}
check_markers() {
    local file=$1 marker
    test -s "$file"
    for marker in GPU-2D-FIX GPU-V3-WRITE GPU-V3-READ GPU-V4-OFFSET; do
        grep -aFq "$marker" "$file"
        echo "$marker OK"
    done
}
source_markers() {
    local dir=$1 marker
    test "$(git -C "$dir" rev-parse HEAD)" = "$GPU_SHA"
    for marker in GPU-2D-FIX GPU-V3-WRITE GPU-V3-READ GPU-V4-OFFSET; do
        git -C "$dir" grep -qF "$marker" HEAD -- rutabaga_gfx/src
        echo "$marker OK"
    done
}
monitor() {
    while :; do
        echo "=== runner health $(date -u +%FT%TZ) ==="
        free -h
        df -h "$GITHUB_WORKSPACE"
        uptime
        sleep 60 >/dev/null 2>&1
    done
}
with_monitor() {
    monitor &
    local pid=$!
    trap "kill $pid 2>/dev/null || true" EXIT
    "$@"
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    trap - EXIT
}
links() {
    ln -sfn crosvm_build/external/crosvm crosvm
    ln -sfn crosvm_build/hardware/google/gfxstream gfxstream
    ln -sfn crosvm_build/external/virglrenderer virglrenderer
    ln -sfn crosvm_build/packages/modules/Virtualization Virtualization
}
verify_package() {
    local dir temp
    dir="$GITHUB_WORKSPACE/runtime-checkpoint"
    (cd "$dir" && sha256sum -c runtime-a830.sha256)
    temp=$(mktemp -d)
    # Package comes only from this repository's trusted workflow/cache.
    tar -xzf "$dir/runtime-a830.tar.gz" -C "$temp"
    test -s "$temp/crosvm"
    test -s "$temp/libvirglrenderer.so"
    test -s "$temp/libgfxstream_backend.so"
    test -s "$temp/libvncserver.so"
    grep -Fxq "GPU_SHA=$GPU_SHA" "$temp/build-receipt.txt"
    check_markers "$temp/crosvm"
    grep -aFq "replacing existing backing" "$temp/libvirglrenderer.so"
    grep -Fxq "GUEST_SHA=f7ee906c19d480fc4ad96b3cc5c62465770a7276" "$temp/build-receipt.txt"
    rm -rf "$temp"
}
case "${1:-}" in
    preflight)
        tmp=$(mktemp -d)
        git init -q "$tmp"
        git -C "$tmp" fetch --depth=1 https://github.com/K9T7/crosvm.git "$GPU_SHA"
        git -C "$tmp" checkout -q --detach FETCH_HEAD
        source_markers "$tmp"
        rm -rf "$tmp"
        ;;
    setup)
        # Same runner and toolchain family used by the earlier successful build.
        sudo rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc
        sudo docker system prune -af || true
        sudo apt-get update -o Acquire::Retries=3
        sudo apt-get install -y git curl python3 build-essential gawk flex bison zip unzip libxml2-utils xsltproc bc binutils-aarch64-linux-gnu libssl-dev libncurses-dev ccache zstd
        mkdir -p "$HOME/bin" "$HOME/.cache/droidvm-ccache"
        curl -fL --retry 4 https://storage.googleapis.com/git-repo-downloads/repo -o "$HOME/bin/repo"
        chmod +x "$HOME/bin/repo"
        echo "$HOME/bin" >> "$GITHUB_PATH"
        rustup target add aarch64-unknown-none-softfloat
        git config --global user.name 'GPU Build'
        git config --global user.email 'build@example.com'
        avail=$(df -BG --output=avail "$GITHUB_WORKSPACE" | tail -1 | tr -dc '0-9')
        if [ "$avail" -gt 45 ]; then
            if sudo fallocate -l 8G /gpu-swapfile && sudo chmod 600 /gpu-swapfile && sudo mkswap /gpu-swapfile && sudo swapon /gpu-swapfile; then
                echo 'Extra swap enabled'
            else
                echo 'Extra swap unavailable; continuing with runner defaults'
                sudo rm -f /gpu-swapfile || true
            fi
        fi
        free -h
        df -h "$GITHUB_WORKSPACE"
        ;;
    prepare)
        export PATH="$HOME/bin:$PATH"
        git switch -C windows-gpu-fix
        # The Windows guest additions and Mesa guest build are not needed for this target.
        sed -i -e '/^clone_at mesa /d' -e '/^clone_at mesa-cross /d' -e '/^clone_at droidvm-guest-additions /d' -e 's/repo sync -c$/repo sync -c -j2/' 1_build_crosvm_prepare.sh
        with_monitor nice -n 10 bash 1_build_crosvm_prepare.sh
        git -C crosvm_build/external/crosvm fetch --depth=1 https://github.com/K9T7/crosvm.git "$GPU_SHA"
        git -C crosvm_build/external/crosvm checkout --detach FETCH_HEAD
        source_markers crosvm_build/external/crosvm
        while read -r project expected; do
            dir="crosvm_build/$project"
            if ! git -C "$dir" cat-file -e "$expected^{commit}" 2>/dev/null; then
                git -C "$dir" fetch --depth=1 "https://github.com/Droid-VM/${project##*/}.git" "$expected" || git -C "$dir" fetch --depth=1 origin "$expected"
            fi
            git -C "$dir" checkout --detach "$expected"
            test "$(git -C "$dir" rev-parse HEAD)" = "$expected"
        done < .github/scripts/a830-host-pins.txt
        vr=crosvm_build/external/virglrenderer
        patch="$GITHUB_WORKSPACE/.github/scripts/a830-virgl-attach.patch"
        if git -C "$vr" apply --check "$patch"; then git -C "$vr" apply "$patch";
        else git -C "$vr" apply --reverse --check "$patch"; fi
        git -C "$vr" diff --check
        grep -Fq 'replacing existing backing' "$vr/src/virglrenderer.c"
        # Record actual revisions; don't pretend unpinned upstream dependencies were frozen previously.
        (
            cd crosvm_build
            printf 'GPU_SHA=%s\n' "$GPU_SHA"
            printf 'META_SHA=%s\n' "$GITHUB_SHA"
            for p in external/crosvm hardware/google/gfxstream external/virglrenderer packages/modules/Virtualization external/libvncserver external/zstd; do
                printf '%s %s\n' "$p" "$(git -C "$p" rev-parse HEAD)"
            done
        ) > crosvm_build/.gpu-source-receipt
        test -f crosvm_build/build/envsetup.sh
        du -sh crosvm_build
        df -h "$GITHUB_WORKSPACE"
        ;;
    verify-source)
        links
        test -f crosvm_build/build/envsetup.sh
        grep -Fxq "GPU_SHA=$GPU_SHA" crosvm_build/.gpu-source-receipt
        source_markers crosvm_build/external/crosvm
        while read -r project expected; do
            case "$project" in external/*|hardware/*|packages/*)
                test "$(git -C "crosvm_build/$project" rev-parse HEAD)" = "$expected" ;;
            esac
        done < crosvm_build/.gpu-source-receipt
        while read -r project expected; do
            test "$(git -C "crosvm_build/$project" rev-parse HEAD)" = "$expected"
        done < .github/scripts/a830-host-pins.txt
        git -C crosvm_build/external/virglrenderer apply --reverse --check "$GITHUB_WORKSPACE/.github/scripts/a830-virgl-attach.patch"
        cat crosvm_build/.gpu-source-receipt
        df -h "$GITHUB_WORKSPACE"
        ;;
    shim)
        bash 2-0_build_shim.sh
        ;;
    compile)
        # Keep the upstream Soong target, collection and library filtering unchanged.
        grep -q '^./2-0_build_shim.sh$' 2_build_crosvm.sh
        grep -q -- '-j8' 2_build_crosvm.sh
        sed -i -e '/^\.\/2-0_build_shim\.sh$/d' -e 's/-j8/-j2/g' 2_build_crosvm.sh
        export CCACHE_DIR="$HOME/.cache/droidvm-ccache"
        mkdir -p "$CCACHE_DIR"
        ccache --max-size=1G
        if grep -q USE_CCACHE crosvm_build/build/soong/cc/config/global.go && grep -q CCACHE_EXEC crosvm_build/build/soong/cc/config/global.go; then
            export USE_CCACHE=1 CCACHE_EXEC=/usr/bin/ccache
            echo 'Soong ccache enabled for supported C/C++ actions'
        else
            echo 'Soong ccache support not confirmed; using normal compiler'
        fi
        with_monitor nice -n 10 bash 2_build_crosvm.sh
        ccache --show-stats || true
        ;;
    package)
        check_markers crosvm_out/crosvm
        for f in libvirglrenderer.so libgfxstream_backend.so libvncserver.so; do
            test -s "crosvm_out/$f"
        done
        grep -aFq 'replacing existing backing' crosvm_out/libvirglrenderer.so
        # Include provenance without altering binaries.
        cp crosvm_build/.gpu-source-receipt crosvm_out/build-receipt.txt
        printf "GUEST_SHA=f7ee906c19d480fc4ad96b3cc5c62465770a7276\n" >> crosvm_out/build-receipt.txt
        mkdir -p runtime-checkpoint
        tar -czf runtime-checkpoint/runtime-a830.tar.gz -C crosvm_out .
        (cd runtime-checkpoint && sha256sum runtime-a830.tar.gz > runtime-a830.sha256)
        verify_package
        ls -lh runtime-checkpoint
        ;;
    verify-package)
        verify_package
        ;;
    release)
        verify_package
        for attempt in 1 2 3; do
            if { timeout 45s gh release view "$RELEASE_TAG" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1 || timeout 60s gh release create "$RELEASE_TAG" --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" --prerelease --title "$RELEASE_TAG" --notes "Experimental DroidVM ARM64 GPU runtime; source $GPU_SHA"; } && timeout 90s gh release upload "$RELEASE_TAG" --repo "$GITHUB_REPOSITORY" runtime-checkpoint/runtime-a830.tar.gz runtime-checkpoint/runtime-a830.sha256 --clobber; then
                echo "https://github.com/$GITHUB_REPOSITORY/releases/tag/$RELEASE_TAG"
                exit 0
            fi
            sleep 10
        done
        exit 1
        ;;
    *) echo 'Unknown stage' >&2; exit 2 ;;
esac
