# shellcheck shell=bash

# Runs before generate-ld-cache, which registers its hook in preFixup.
postFixupHooks+=(_nixLdCacheAuditOutputs)

nixLdCacheAudit() {
    local file
    for file in "$@"; do
        @patchelf@ --set-audit @plugin@ "$file"
    done
}

_nixLdCacheAuditOutputs() {
    if [ -n "${dontNixLdCacheAudit-}" ]; then return; fi

    local output file
    for output in $(getAllOutputNames); do
        while IFS= read -r -d '' file; do
            if ! isELF "$file"; then continue; fi
            # The loader only reads DT_AUDIT from the main program.
            if ! @patchelf@ --print-interpreter "$file" &> /dev/null; then continue; fi
            nixLdCacheAudit "$file"
        done < <(find "${!output}" -type f -print0)
    done
}
