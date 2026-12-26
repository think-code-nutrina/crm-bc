#!/usr/bin/env bash
# Compiles both extensions on macOS or Linux, without a Business Central container (Magic CRM PRD
# 0036, 0045), from one source:
#
#   ./compile.sh            -> MagicCRMSync.app (push: src/core + src/push, push/app.json)
#                              MagicCRMApi.app  (pull: src/core + src/api, api/app.json)
#
# AL compiles one folder per app, so each build is assembled in build/<push|api> (gitignored) from
# core and its own folder: the shared code is copied, not referenced. Rejected: a third app holding
# core that both depend on - three apps to install and version, and a dependency a partner manages,
# to save a copy step here.
#
# What it fetches, once, into ~/.cache/magic-crm-al (AL_CACHE to change it), from public sources only.
# Not inside this folder: the compiler compiles every .al file under the project, and the AL
# extension ships templates that are .al files.
#   - the AL Language extension (the VS Code marketplace, ms-dynamics-smb.al), whose bin/ holds the
#     compiler as a portable .NET assembly, alc.dll;
#   - the .NET runtime that assembly targets, unless `dotnet` with that runtime is on the PATH
#     (Microsoft's release CDN, the plain archive - no install script is run);
#   - Microsoft's symbol packages for Business Central 26, the floor app.json names: Platform
#     (System), System Application, Business Foundation, Base Application and Application, from the
#     public MSSymbols NuGet feed, into .alpackages here (gitignored), the compiler's default.
#
# Rejected: compiling only in the bctest container (compile.ps1). That needs the Windows machine the
# container runs on; this needs neither the container nor a sign-in. compile.ps1 stays for the
# container, where the compiler and symbols are the container's own (the Magic CRM repository's docs/erp-bc-container.md, 9.1).
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
cache="${AL_CACHE:-$HOME/.cache/magic-crm-al}"
packages="$here/.alpackages"
mkdir -p "$cache" "$packages"

AL_VERSION="18.1.2842859"        # the AL Language extension; 18.x is the compiler the container ships
DOTNET_VERSION="10.0.15"         # what alc.dll's runtimeconfig asks for (net10.0)
BC_APPS="26.0.30643.32890"       # System Application, Business Foundation, Base Application, Application
BC_PLATFORM="26.0.32953"         # System.app
FEED="https://dynamicssmb2.pkgs.visualstudio.com/571e802d-b44b-45fc-bd41-4cfddec73b44/_packaging/b656b10c-3de0-440c-900c-bc2e4e86d84c/nuget/v3/flat2"

# ---------- the compiler ----------
alc="$cache/al-$AL_VERSION/extension/bin/alc.dll"
if [ ! -f "$alc" ]; then
	echo "Fetching the AL Language extension $AL_VERSION"
	curl -fsSL -o "$cache/al.vsix.gz" \
		"https://marketplace.visualstudio.com/_apis/public/gallery/publishers/ms-dynamics-smb/vsextensions/al/$AL_VERSION/vspackage"
	# The marketplace serves the .vsix gzip-compressed.
	if gzip -t "$cache/al.vsix.gz" 2>/dev/null; then
		gunzip -c "$cache/al.vsix.gz" > "$cache/al.vsix"
	else
		mv "$cache/al.vsix.gz" "$cache/al.vsix"
	fi
	rm -rf "$cache/al-$AL_VERSION"
	mkdir -p "$cache/al-$AL_VERSION"
	unzip -q "$cache/al.vsix" -d "$cache/al-$AL_VERSION"
fi

# ---------- the runtime ----------
dotnet=""
if command -v dotnet >/dev/null 2>&1 && dotnet --list-runtimes 2>/dev/null | grep -q "Microsoft.NETCore.App 10\."; then
	dotnet="dotnet"
else
	dotnet="$cache/dotnet-$DOTNET_VERSION/dotnet"
	if [ ! -x "$dotnet" ]; then
		case "$(uname -s)-$(uname -m)" in
			Darwin-arm64) rid="osx-arm64" ;;
			Darwin-x86_64) rid="osx-x64" ;;
			Linux-x86_64) rid="linux-x64" ;;
			Linux-aarch64 | Linux-arm64) rid="linux-arm64" ;;
			*) echo "No .NET runtime for $(uname -s) $(uname -m); install .NET 10 and run again." >&2; exit 1 ;;
		esac
		echo "Fetching the .NET runtime $DOTNET_VERSION ($rid)"
		curl -fsSL -o "$cache/dotnet.tar.gz" \
			"https://builds.dotnet.microsoft.com/dotnet/Runtime/$DOTNET_VERSION/dotnet-runtime-$DOTNET_VERSION-$rid.tar.gz"
		mkdir -p "$cache/dotnet-$DOTNET_VERSION"
		tar -xzf "$cache/dotnet.tar.gz" -C "$cache/dotnet-$DOTNET_VERSION"
	fi
fi

# ---------- the symbols ----------
symbol() { # <package id> <version> <the .app's file name, or its start>
	local id="$1" version="$2" lower
	lower="$(echo "$id" | tr '[:upper:]' '[:lower:]')"
	if ls "$packages/$3"* >/dev/null 2>&1; then return; fi
	echo "Fetching $id $version"
	curl -fsSL -o "$cache/$lower.$version.nupkg" "$FEED/$lower/$version/$lower.$version.nupkg"
	unzip -q -o -j "$cache/$lower.$version.nupkg" '*.app' -d "$packages"
}
symbol Microsoft.Platform.symbols "$BC_PLATFORM" "System.app"
symbol Microsoft.SystemApplication.symbols.63ca2fa4-4f03-4f2b-a480-172fef340d3f "$BC_APPS" "Microsoft_System Application_"
symbol Microsoft.BusinessFoundation.symbols.f3552374-a1f2-4356-848e-196002525837 "$BC_APPS" "Microsoft_Business Foundation_"
symbol Microsoft.BaseApplication.symbols.437dbf0e-84ff-417a-965d-ed2bb9650972 "$BC_APPS" "Microsoft_Base Application_"
symbol Microsoft.Application.symbols "$BC_APPS" "Microsoft_Application_"

# ---------- check the sources ----------
# What each build may not contain, and the contract both must serve, before anything is compiled.
node "$here/scripts/policy.mjs"
node "$here/scripts/contract.mjs"
node "$here/scripts/contract-md.mjs"
node "$here/scripts/metadata.mjs"

# ---------- compile ----------
build() { # <push|api> <the .app's name>
	local dir="$here/build/$1"
	rm -rf "$dir"
	mkdir -p "$dir/src"
	cp "$here/$1/app.json" "$dir/app.json"
	cp -R "$here/src/core" "$dir/src/core"
	cp -R "$here/src/$1" "$dir/src/$1"
	"$dotnet" "$alc" /project:"$dir" /packagecachepath:"$packages" /out:"$here/$2"
	# The .app this makes is the one uploaded to Business Central: it can be neither debugged nor
	# its source downloaded, whatever app.json said when it was built (CRM-522).
	node "$here/scripts/policy.mjs" "$here/$2"
}
build push MagicCRMSync.app
build api MagicCRMApi.app
