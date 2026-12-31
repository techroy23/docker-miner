#!/bin/sh
set -eu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp scripts/provider_release.sh "$work/"
sed "s|^APP_DIR=.*|APP_DIR=\"$work\"|" scripts/provider_common.sh > "$work/common.sh"
. "$work/common.sh"
A_SYS_ARCH=amd64
PROVIDER_NAME=urnetwork_amd64_nightly
echo old > "$VERSION_FILE"
echo original > "$work/$PROVIDER_NAME"
assets='[{"tag_name":"v1","assets":[{"name":"urnetwork-provider-1-linux-amd64.tar.gz"},
{"name":"urnetwork-provider-1.tar.gz"},{"name":"urnetwork-provider-1.x86_64.rpm"}]}]'
# Exercise the real release lookup with scripted HTTP responses, not network calls.
(
    curl() {
        headers='' body='' auth=''
        while [ "$#" -gt 0 ]; do
            case "$1" in
                -D) headers=$2; shift ;;
                -o) body=$2; shift ;;
                -H) auth=$2; shift ;;
            esac
            shift
        done
        test "$auth" = "$expected_auth" || return 1
        test -n "$headers" && test -n "$body" || return 1
        attempt=$(cat "$work/attempt")
        attempt=$((attempt + 1))
        echo "$attempt" > "$work/attempt"
        status=$first_status
        if [ "$attempt" -gt 1 ] && [ "$recover" = yes ]; then status=200; fi
        printf 'HTTP/2 %s\r\n' "$status" > "$headers"
        if [ "$status" = 200 ]; then
            printf '%s' "$assets" > "$body"
        else
            printf '%b' "$rate_headers" >> "$headers"
            printf '%s' '{"message":"rate limit exceeded"}' > "$body"
        fi
        printf '%s' "$status"
    }
    sleep() { echo "$1" >> "$work/delays"; }
    date() { echo 1000; }
    reset_http() {
        echo 0 > "$work/attempt"
        : > "$work/delays"
    }
    lookup() { provider_tag -H 'Authorization: Bearer test-token'; }
    recover=yes
    expected_auth='Authorization: Bearer test-token'
    reset_http
    first_status=200
    rate_headers=''
    test "$(lookup)" = v1
    test "$(cat "$work/attempt")" = 1
    test ! -s "$work/delays"

    # Runtime release checks continue to work without a CI token.
    reset_http
    expected_auth=''
    test "$(provider_tag)" = v1
    test "$(cat "$work/attempt")" = 1
    expected_auth='Authorization: Bearer test-token'

    for first_status in 403 429; do
        reset_http
        rate_headers='Retry-After: 7\r\n'
        test "$(lookup)" = v1
        test "$(cat "$work/attempt")" = 2
        test "$(cat "$work/delays")" -ge 7
    done
    reset_http
    first_status=403
    rate_headers='X-RateLimit-Remaining: 0\r\nX-RateLimit-Reset: 1020\r\nRetry-After: 7\r\n'
    test "$(lookup)" = v1
    test "$(cat "$work/delays")" -ge 20

    reset_http
    rate_headers=''
    test "$(lookup)" = v1
    test "$(cat "$work/delays")" -ge 60

    reset_http
    recover=no
    rate_headers='Retry-After: 1\r\n'
    if lookup; then exit 1; fi
    test "$(cat "$work/attempt")" = 3
    test "$(wc -l < "$work/delays")" = 2

    reset_http
    rate_headers='Retry-After: 99999\r\n'
    if lookup; then exit 1; fi
    test "$(cat "$work/attempt")" = 1
    test ! -s "$work/delays"

    reset_http
    rate_headers='X-RateLimit-Remaining: 0\r\nX-RateLimit-Reset: 99999\r\n'
    if lookup; then exit 1; fi
    test "$(cat "$work/attempt")" = 1
    test ! -s "$work/delays"

    reset_http
    rate_headers='X-RateLimit-Remaining: 0\r\n'
    if lookup; then exit 1; fi
    test "$(cat "$work/attempt")" = 1
    test ! -s "$work/delays"

    reset_http
    first_status=404
    rate_headers=''
    if lookup; then exit 1; fi
    test "$(cat "$work/attempt")" = 1
    test ! -s "$work/delays"

    reset_http
    recover=yes
    first_status=503
    test "$(lookup)" = v1
    test "$(cat "$work/attempt")" = 2
    test "$(cat "$work/delays")" -ge 1
)
provider_release_fetch() { echo "$assets"; }
provider_fetch() {
    case "$1" in
        */v1/urnetwork-provider-1.tar.gz) cp "$work/test.tgz" "$3" ;;
        *) return 1 ;;
    esac
}
test "$(provider_tag)" = v1
if (assets=$(echo "$assets" | jq 'del(.[0].assets[1])'); provider_tag); then exit 1; fi
if (assets=$(echo "$assets" | jq '.[0].assets += [.[0].assets[1]]'); provider_tag); then exit 1; fi
mkdir -p "$work/linux/amd64" "$work/linux/arm64"
echo updated > "$work/linux/amd64/provider"
echo corrupt > "$work/test.tgz"
for mode in corrupt partial complete; do
    case "$mode" in
        partial) tar -czf "$work/test.tgz" -C "$work" linux/amd64 ;;
        complete) echo arm > "$work/linux/arm64/provider"
                  tar -czf "$work/test.tgz" -C "$work" linux ;;
    esac
    func_check_update
    if [ "$mode" != complete ]; then
        test "$(cat "$VERSION_FILE")" = old
        test "$(cat "$work/$PROVIDER_NAME")" = original
    fi
done
test "$(cat "$VERSION_FILE")" = 1
test "$(cat "$work/$PROVIDER_NAME")" = updated
test -x "$work/$PROVIDER_NAME"
