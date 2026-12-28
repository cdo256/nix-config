# SOPS_FILE := "./secrets/secretes.yaml"
VM := "vm1"
HOST := env_var_or_default("HOST", `hostname`)
USER := "$USER"
EMAIL := 'cdo@mutix.org'
DEFAULT_NH_ARGS := "--quiet --no-nom"
SECRETS_DIR := "/home/cdo/.local/secure/mutix"
SOPS_FILE := "/home/cdo/.local/secure/mutix/.sops.yaml"

default:
    @just switch

build host=HOST *args=DEFAULT_NH_ARGS:
    nh os build . -H {{host}} --out-link ./results/system {{args}}

switch host=HOST *args=DEFAULT_NH_ARGS:
    nh os switch . -H {{host}} {{args}}

switch-local-secrets host=HOST *args=DEFAULT_NH_ARGS:
    nh os switch . -H {{host}} --override-input secrets "path:{{SECRETS_DIR}}" --no-write-lock-file {{args}}

build-home kind="client" *args=DEFAULT_NH_ARGS:
    nh home build . -c {{kind}} --out-link ./results/home {{args}}

switch-home kind="client" *args=DEFAULT_NH_ARGS:
    nh home switch . -c {{kind}} {{args}}

build-incus-image alias="nix-dev" out_link="results/nix-dev" replace="false":
    #!/usr/bin/env bash
    set -euo pipefail

    if [[ "{{replace}}" != "true" && "{{replace}}" != "false" ]]; then
        echo "replace must be either true or false" >&2
        exit 2
    fi

    if sudo incus image info "{{alias}}" >/dev/null 2>&1; then
        if [[ "{{replace}}" != "true" ]]; then
            echo "Refusing to replace existing Incus image alias: {{alias}}" >&2
            echo "Re-run with: just build-incus-image {{alias}} {{out_link}} true" >&2
            exit 1
        fi
    fi

    nix build .#nix-dev \
        --out-link "{{out_link}}" \
        --no-write-lock-file

    import_args=(
        "{{out_link}}/metadata.tar.xz"
        "{{out_link}}/rootfs.tar.xz"
        --alias "{{alias}}"
    )
    if [[ "{{replace}}" == "true" ]]; then
        import_args+=(--reuse)
    fi

    sudo incus image import "${import_args[@]}"
    sudo incus image info "{{alias}}"

generate-hardware-config host=HOST:
    sudo nixos-generate-config --show-hardware-config > systems/{{host}}/hardware.nix

recover-github-token:
    #!/usr/bin/env bash
    set -euo pipefail

    secrets_dir="$HOME/.local/secure/mutix"
    secrets_file="$secrets_dir/hosts/{{HOST}}.yaml"

    git -C "$secrets_dir" pull
    nix run nixpkgs#sops -- "$secrets_file"

    nix_config="$(
        nix run nixpkgs#sops -- decrypt \
            --extract '["nixos-github-token"]' \
            "$secrets_file"
    )"

    NIX_CONFIG="$nix_config" \
        nh os switch \
            --override-input secrets "path:$secrets_dir" \
            --no-write-lock-file

    NIX_CONFIG="$nix_config" \
        nix flake update secrets \
            --override-input secrets "path:$secrets_dir"

    just switch

build-vm host=VM *args=DEFAULT_NH_ARGS:
    nh os build-vm -H {{host}} --out-link ./results/vm {{args}}

run-vm host=VM: build-vm
    sudo ./results/vm/bin/run-{{host}}-vm

generate-ssh-key:
    -! stat ~/.ssh/id_ed25519 && ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -N '' -C {{EMAIL}}

generate-nixbuild-key:
    #!/usr/bin/env bash
    set -euo pipefail
    key_file=/etc/nix/nixbuild-key

    if [[ -e "$key_file" || -e "$key_file.pub" ]]; then
        echo "Refusing to overwrite existing nixbuild.net key at $key_file" >&2
        exit 1
    fi

    sudo install -d -m 0755 /etc/nix
    sudo ssh-keygen -t ed25519 -f "$key_file" -N '' -C nixbuild.net
    sudo chmod 0600 "$key_file"
    sudo chmod 0644 "$key_file.pub"
    echo "Register this public key with nixbuild.net:"
    sudo cat "$key_file.pub"

test-nixbuild:
    sudo nix store ping --store ssh-ng://eu.nixbuild.net

generate-age-key: generate-ssh-key
    #!/usr/bin/env -S bash -x
    sudo mkdir -p /etc/sops/age/
    if ! [[ -s /etc/sops/age/keys.txt ]]; then
        sudo nix --extra-experimental-features 'nix-command flakes' run nixpkgs#ssh-to-age -- -private-key -i ~/.ssh/id_ed25519 | sudo tee /etc/sops/age/keys.txt
        sudo chmod 0600 /etc/sops/age/keys.txt
    fi

generate-user-age-key: generate-ssh-key
    #!/usr/bin/env -S bash -x
    mkdir -p ~/.config/sops/age/
    if ! [[ -s ~/.config/sops/age/user-keys.txt ]]; then
        nix --extra-experimental-features 'nix-command flakes' shell nixpkgs#age -c age-keygen -o ~/.config/sops/age/user-keys.txt
        chmod 0600 ~/.config/sops/age/user-keys.txt
        echo "Generated user age key. Public key:"
        nix --extra-experimental-features 'nix-command flakes' shell nixpkgs#age -c age-keygen -y ~/.config/sops/age/user-keys.txt
    fi

add-sops-key: generate-age-key
    #!/usr/bin/env -S bash -x
    sudo mkdir -p /etc/sops/age/
    AGE_KEY=`sudo nix --extra-experimental-features 'nix-command flakes' shell nixpkgs#age -c age-keygen -y /etc/sops/age/keys.txt`
    if grep -i "{{HOST}}" {{SOPS_FILE}}; then
        echo "NOTE: {{HOST}} is already present in '{{SOPS_FILE}}'. Refusing to override."
        exit 1
    fi
    sed -i "/^keys:/a\\  - &{{HOST}} $AGE_KEY" {{SOPS_FILE}}
    sed -i "/^[[:space:]]*-[[:space:]]*age:[[:space:]]*$/a\\          - *{{HOST}}" {{SOPS_FILE}}

add-user-sops-key: generate-user-age-key
    #!/usr/bin/env -S bash -x
    USER_AGE_KEY=`nix --extra-experimental-features 'nix-command flakes' shell nixpkgs#age -c age-keygen -y ~/.config/sops/age/user-keys.txt`
    if grep -i "{{HOST}}_user" {{SOPS_FILE}}; then
        echo "NOTE: {{HOST}}_user is already present in '{{SOPS_FILE}}'. Refusing to override."
        exit 1
    fi
    sed -i "/^keys:/a\\  - &{{HOST}}_user $USER_AGE_KEY" {{SOPS_FILE}}
    sed -i "/^[[:space:]]*-[[:space:]]*age:[[:space:]]*$/a\\          - *{{HOST}}_user" {{SOPS_FILE}}

try-add-sops-key:
    -! grep {{HOST}} {{SOPS_FILE}} && just add-sops-key

add-age-key-to-secrets key:
    #!/usr/bin/env bash
    set -euo pipefail
    secrets_file="{{SECRETS_DIR}}/hosts/{{HOST}}.yaml"
    mkdir -p "$(dirname "$secrets_file")"
    if [[ -e "$secrets_file" ]]; then
        sops -r -i --add-age "{{key}}" "$secrets_file"
    else
        temporary_file="$(mktemp "${secrets_file}.XXXXXX")"
        trap 'rm -f "$temporary_file"' EXIT
        printf '{}\n' | sops --encrypt --input-type yaml --output-type yaml --age "{{key}}" /dev/stdin >"$temporary_file"
        mv "$temporary_file" "$secrets_file"
        trap - EXIT
    fi
    git -C "{{SECRETS_DIR}}" add "hosts/{{HOST}}.yaml"
    git -C "{{SECRETS_DIR}}" commit -m "Add {{HOST}} key to hosts/{{HOST}}.yaml."
    git -C "{{SECRETS_DIR}}" push

git-auth:
    gh auth login --git-protocol https --web

clone-private:
    gh auth setup-git
    mkdir -p ~/.local/secure/
    if [[ -d ~/.local/secure/mutix/.git ]]; then git -C ~/.local/secure/mutix pull; else gh repo clone cdo256/private ~/.local/secure/mutix; fi

bootstrap:
    just git-auth
    just clone-private
    just try-add-sops-key
