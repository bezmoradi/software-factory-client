#!/bin/sh
set -eu

version='@VERSION@'
compose_sha256='@COMPOSE_SHA256@'
engine_version='@ENGINE_VERSION@'
engine_install_sha256='@ENGINE_INSTALL_SHA256@'

project=software-factory-client
latest=https://github.com/bezmoradi/software-factory-client/releases/latest/download/install.sh
base="https://github.com/bezmoradi/software-factory-client/releases/download/v$version"
engine_base="https://github.com/bezmoradi/software-factory/releases/download/v$engine_version"
lowest_compose=2.24.4
lowest_engine=28
LC_ALL=C
export LC_ALL

stop() {
	printf 'Install stopped: %s\n' "$1" >&2
	exit 1
}

digits() {
	case $1 in
	'' | *[!0-9]*) return 1 ;;
	esac
	return 0
}

compose_new_enough() {
	v=${1#v}
	case $v in
	*.*.*) ;;
	*) return 1 ;;
	esac
	major=${v%%.*}
	rest=${v#*.}
	minor=${rest%%.*}
	patch=${rest#*.}
	patch=${patch%%[!0-9]*}
	if ! digits "$major" || ! digits "$minor" || ! digits "$patch"; then
		return 1
	fi
	if [ "$major" -gt 2 ] || { [ "$major" -eq 2 ] && [ "$minor" -gt 24 ]; } || { [ "$major" -eq 2 ] && [ "$minor" -eq 24 ] && [ "$patch" -ge 4 ]; }; then
		return 0
	fi
	return 1
}

sha256_of() {
	if command -v sha256sum >/dev/null 2>&1; then
		sum=$(sha256sum "$1") || return 1
	else
		sum=$(shasum -a 256 "$1") || return 1
	fi
	printf '%s\n' "${sum%% *}"
}

fetch() {
	url=$1
	part=$2
	want=$3
	rm -f "$part"
	if ! curl -fsSL --proto '=https' --tlsv1.2 --retry 3 -o "$part" "$url"; then
		rm -f "$part"
		stop "couldn't download $url; nothing in $home was changed."
	fi
	if ! got=$(sha256_of "$part") || [ "$got" != "$want" ]; then
		rm -f "$part"
		stop "$url doesn't match the SHA-256 this script carries, so the download was removed and nothing in $home was changed."
	fi
}

open_page() {
	[ "${SF_CLIENT_OPEN:-1}" != 0 ] || return 0
	if [ "$(uname -s)" = Darwin ] && command -v open >/dev/null 2>&1; then
		open "$1" >/dev/null 2>&1 || true
	elif command -v xdg-open >/dev/null 2>&1; then
		xdg-open "$1" >/dev/null 2>&1 || true
	fi
}

main() {
	exec </dev/null
	case $version$compose_sha256$engine_version$engine_install_sha256 in
	*@*) stop "this is the template in the repository, not a release's script. Install with: curl -fsSL $latest | sh" ;;
	esac

	command -v curl >/dev/null 2>&1 || stop "curl isn't installed. Install curl and run this again."
	if ! command -v sha256sum >/dev/null 2>&1 && ! command -v shasum >/dev/null 2>&1; then
		stop "neither sha256sum nor shasum is installed, so the downloads can't be checked. Install coreutils (or perl's shasum) and run this again."
	fi
	command -v docker >/dev/null 2>&1 || stop "docker isn't installed. Install Docker Desktop (macOS, Windows) or Docker Engine with the Compose plugin (Linux): https://docs.docker.com/get-docker/"
	compose=$(docker compose version --short 2>/dev/null) || stop "docker compose doesn't run. Install the Docker Compose plugin, $lowest_compose or later: https://docs.docker.com/compose/install/"
	compose_new_enough "$compose" || stop "this needs Docker Compose $lowest_compose or later, and docker compose version --short gave $compose. Update Docker Desktop, or the Compose plugin on Linux."
	daemon=$(docker version --format '{{.Server.Version}}' 2>/dev/null) || stop "Docker's daemon doesn't answer. Start Docker Desktop, or the docker service on Linux, and run this again."
	if ! digits "${daemon%%.*}" || [ "${daemon%%.*}" -lt "$lowest_engine" ]; then
		stop "this needs Docker Engine $lowest_engine or later, and the daemon is $daemon. Update Docker Desktop, or Docker Engine on Linux."
	fi

	port=${SF_CLIENT_PORT:-7790}
	if ! digits "$port" || [ "$port" -lt 1 ] || [ "$port" -gt 65535 ]; then
		stop "SF_CLIENT_PORT must be a port from 1 to 65535, and it is $port."
	fi
	origin="http://127.0.0.1:$port"

	[ -n "${HOME:-}" ] || [ -n "${SF_CLIENT_HOME:-}" ] || stop "HOME isn't set. Set SF_CLIENT_HOME to the folder to install into."
	home=${SF_CLIENT_HOME:-$HOME/software-factory-client}
	case $home in
	/*) ;;
	*) home="$(pwd)/$home" ;;
	esac
	[ ! -e "$home/.git" ] || stop "$home is a git clone. Run npm start there, or set SF_CLIENT_HOME to another folder for the release."
	mkdir -p "$home" || stop "couldn't make the folder $home."
	cd "$home" || stop "couldn't go into $home."

	fetch "$base/compose.yaml" compose.yaml.download "$compose_sha256"
	fetch "$engine_base/install.sh" engine-install.sh.download "$engine_install_sha256"

	echo "Installing Software Factory's engine $engine_version, which trusts the page at $origin."
	if ! SF_CLIENT_ORIGIN=$origin sh engine-install.sh.download; then
		rm -f engine-install.sh.download compose.yaml.download
		stop "the engine's install stopped; its message is above."
	fi
	rm -f engine-install.sh.download
	mv -f compose.yaml.download compose.yaml || stop "couldn't write $home/compose.yaml."

	echo "Starting Software Factory's page $version. Compose pulls the image if it is new."
	docker compose -p "$project" -f compose.yaml up -d --wait --remove-orphans || stop "docker compose up failed; its messages are above, and docker compose -p $project logs shows the page's log."

	echo "Software Factory's page $version is installed in $home and runs at $origin, with the engine $engine_version."
	echo "To stop both: docker compose -p $project down && docker compose -p software-factory down. Your projects, tokens and settings stay in Docker's volumes."
	open_page "$origin"
}

main "$@"
