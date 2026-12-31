#!/bin/sh
# Shared by Actions, the Docker build and the running container.
provider_fetch() {
    curl -fsSL --retry 3 --retry-delay 5 --connect-timeout 20 --max-time 600 "$@"
}

# Release API retries must honor GitHub's rate-limit headers. Archive downloads
# use provider_fetch separately and never receive the API authorization header.
provider_release_fetch() (
    workdir=$(mktemp -d) || exit 1
    trap 'rm -rf "$workdir"' EXIT
    attempt=1
    while :; do
        if status=$(curl -sSL --connect-timeout 20 --max-time 60 \
            -D "$workdir/headers" -o "$workdir/body" -w '%{http_code}' "$@"); then
            case "$status" in
                200) cat "$workdir/body"; exit $? ;;
                403|429|408|5??) ;;
                *) echo "Provider release API returned HTTP $status" >&2; exit 1 ;;
            esac
        else
            status=transport
        fi
        if [ "$attempt" -ge 3 ]; then
            echo "Provider release API failed ($status) after $attempt attempts" >&2
            exit 1
        fi

        # Retry-After and primary-limit reset are minimum waits. If neither
        # applies, GitHub asks for at least one minute on rate-limit responses.
        # Refuse to retry early when the required wait exceeds our budget.
        if [ "$status" = 403 ] || [ "$status" = 429 ]; then
            delay=$(awk -v now="$(date +%s)" -v attempt="$attempt" '
                /^HTTP\// { retry=""; remaining=""; reset="" }
                { sub(/\r$/, ""); key=tolower($1) }
                key=="retry-after:" { retry=$2 }
                key=="x-ratelimit-remaining:" { remaining=$2 }
                key=="x-ratelimit-reset:" { reset=$2 }
                END {
                    if (remaining == "0" && reset !~ /^[0-9]+$/) exit 1
                    wait=0
                    if (retry ~ /^[0-9]+$/) wait=retry+0
                    if (remaining == "0" && reset-now > wait) wait=reset-now
                    floor=60*(2^(attempt-1))
                    if (retry !~ /^[0-9]+$/ && remaining != "0") wait=floor
                    srand()
                    if (wait > 300) exit 1
                    jitter=floor
                    if (jitter > 300-wait) jitter=300-wait
                    print int(wait)+int(rand()*(jitter+1))
                }
            ' "$workdir/headers") || {
                echo "Provider release API rate limit ($status): reset exceeds retry budget or is unknown" >&2
                exit 1
            }
        else
            delay=$(awk -v attempt="$attempt" 'BEGIN { srand(); print 1+int(rand()*(5*2^(attempt-1))) }')
        fi
        echo "Provider release API failed ($status); retrying in ${delay}s (attempt $((attempt+1))/3)" >&2
        sleep "$delay" || exit 1
        attempt=$((attempt+1))
    done
)

provider_tag() (
    api=https://api.github.com/repos/urnetwork/build/releases
    page=1
    while [ "$page" -le 10 ]; do
        releases=$(provider_release_fetch "$@" "$api?page=$page&per_page=10") || exit 1
        tag=$(printf '%s' "$releases" | jq -r '
            if type != "array" then error("Expected GitHub release list") else . end
            | first(.[] | select(any(.assets[]?; .name | startswith("urnetwork-provider-"))))
            | select(. != null)
            | .tag_name as $tag
            | ("urnetwork-provider-" + ($tag | ltrimstr("v")) + ".tar.gz") as $name
            | if ($tag | test("^v?[0-9][A-Za-z0-9._-]*$"))
                 and ([.assets[] | select(.name == $name)] | length == 1)
              then $tag else error("Expected one combined archive " + $name) end
        ') || exit 1
        if [ -n "$tag" ]; then
            echo "$tag"
            exit 0
        fi
        printf '%s' "$releases" | jq -e 'length == 10' >/dev/null || break
        page=$((page + 1))
    done
    echo "No provider release found through page $page" >&2
    exit 1
)

provider_archive() (
    tag=$1
    file="urnetwork-provider-${tag#v}.tar.gz"
    echo "Downloading $file" >&2
    provider_fetch "https://github.com/urnetwork/build/releases/download/$tag/$file" -o "$2" || exit 1
    tar --warning=no-unknown-keyword -tzf "$2" linux/amd64/provider linux/arm64/provider >/dev/null || {
        echo "Invalid $file or missing Linux amd64/arm64 provider" >&2
        exit 1
    }
)

provider_extract() {
    tar --warning=no-unknown-keyword -xOzf "$1" "linux/$2/provider" > "$3" &&
        test -s "$3" && chmod +x "$3"
}
