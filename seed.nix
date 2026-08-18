{ config, pkgs, lib, modulesPath, ... }:

let

  # ====================================================
  # PRIVILEGED RECONFIGURATION CONTROLLER
  # ====================================================

  seedController = pkgs.writeShellApplication {
    name = "seed-controller";

    runtimeInputs = with pkgs; [
      coreutils
      nixos-rebuild-ng
      util-linux
    ];

    text = ''
      set -euo pipefail

      MODE="$1"

      WORK="/tmp/seed-work"
      PROPOSAL="$WORK/proposed.nix"

      RUNTIME="/var/lib/seed/runtime"

      GENERATED="$RUNTIME/generated.nix"
      PREVIOUS="$RUNTIME/generated.previous.nix"
      CANDIDATE="$RUNTIME/generated.candidate.nix"


      sync_workspace() {
        mkdir -p "$WORK"

        cp "$GENERATED" "$WORK/current.nix"

        chown seed:users "$WORK/current.nix"
        chmod 0644 "$WORK/current.nix"
      }


      require_tty() {
        if ! tty -s; then
          echo "Seed changes require an interactive local terminal."
          exit 1
        fi
      }


      apply_change() {
        local approval_mode="''${1:-interactive}"


        if [ "$approval_mode" = "interactive" ]; then
          require_tty
        fi


        if [ ! -f "$PROPOSAL" ]; then
          echo
          echo "No proposal exists at:"
          echo
          echo "  $PROPOSAL"
          echo
          echo "Codex must create proposed.nix first."
          echo

          exit 1
        fi


        if [ ! -f "$GENERATED" ]; then
          echo
          echo "Seed runtime state is missing:"
          echo
          echo "  $GENERATED"
          echo

          exit 1
        fi


        # Freeze the proposal under root ownership before
        # evaluating or activating it.

        install \
          -m 0644 \
          -o root \
          -g root \
          "$PROPOSAL" \
          "$CANDIDATE"


        echo
        echo "======================================"
        echo "        PROPOSED SEED CHANGE"
        echo "======================================"
        echo

        cat "$CANDIDATE"

        echo
        echo "======================================"
        echo


        if [ "$approval_mode" = "interactive" ]; then

          echo "This NixOS module will execute with"
          echo "system privileges if activated."
          echo
          echo "Review it carefully."
          echo

          printf 'Type APPLY to build and activate it: '

          read -r confirmation </dev/tty


          if [ "$confirmation" != "APPLY" ]; then

            echo
            echo "Cancelled."

            rm -f "$CANDIDATE"

            exit 0

          fi

        else

          echo "Automatic Seed capability update authorized."
          echo

        fi


        # Save the currently active dynamic declaration.

        cp "$GENERATED" "$PREVIOUS"


        # Promote the candidate to the active declaration.

        mv "$CANDIDATE" "$GENERATED"


        echo
        echo "Building candidate Seed generation..."
        echo


        # ------------------------------------------------
        # BUILD
        # ------------------------------------------------
        #
        # First make sure the proposed system evaluates
        # and builds successfully without activating it.

        if ! (
          cd "$RUNTIME"

          nixos-rebuild \
            build \
            --flake .#seed-runtime
        ); then

          echo
          echo "======================================"
          echo "          SEED BUILD FAILED"
          echo "======================================"
          echo
          echo "Restoring previous declaration."
          echo

          cp "$PREVIOUS" "$GENERATED"

          sync_workspace

          exit 1
        fi


        echo
        echo "Build succeeded."
        echo
        echo "Activating for this live session..."
        echo


        # ------------------------------------------------
        # ACTIVATE
        # ------------------------------------------------
        #
        # TEST is intentional.
        #
        # It activates the new system but does not make it
        # the permanent boot configuration.

        if ! (
          cd "$RUNTIME"

          nixos-rebuild \
            test \
            --flake .#seed-runtime
        ); then

          echo
          echo "======================================"
          echo "       SEED ACTIVATION FAILED"
          echo "======================================"
          echo
          echo "Attempting rollback..."
          echo

          cp "$PREVIOUS" "$GENERATED"


          (
            cd "$RUNTIME"

            nixos-rebuild \
              test \
              --flake .#seed-runtime
          ) || true


          sync_workspace

          exit 1
        fi


        # Expose the newly active declaration to Codex.

        sync_workspace


        # Proposal is no longer needed.

        rm -f "$PROPOSAL"


        echo
        echo "======================================"
        echo "        SEED IMPROVEMENT ACTIVE"
        echo "======================================"
        echo
        echo "The requested capability is now active"
        echo "for this Seed boot session."
        echo
      }


      rollback_change() {
        require_tty


        if [ ! -f "$PREVIOUS" ]; then

          echo
          echo "There is no previous Seed declaration"
          echo "to restore."
          echo

          exit 1
        fi


        echo
        echo "======================================"
        echo "         PREVIOUS SEED STATE"
        echo "======================================"
        echo

        cat "$PREVIOUS"

        echo
        echo "======================================"
        echo

        printf 'Type ROLLBACK to restore it: '

        read -r confirmation </dev/tty


        if [ "$confirmation" != "ROLLBACK" ]; then

          echo
          echo "Cancelled."

          exit 0

        fi


        cp \
          "$GENERATED" \
          "$RUNTIME/generated.failed.nix"


        cp \
          "$PREVIOUS" \
          "$GENERATED"


        echo
        echo "Activating previous Seed state..."
        echo


        if ! (
          cd "$RUNTIME"

          nixos-rebuild \
            test \
            --flake .#seed-runtime
        ); then

          echo
          echo "Rollback activation failed."

          exit 1
        fi


        sync_workspace


        echo
        echo "Previous Seed declaration restored."
        echo
      }


      case "$MODE" in

        apply)

          apply_change interactive

          ;;


        apply-auto)

          apply_change automatic

          ;;


        rollback)

          rollback_change

          ;;


        *)

          echo
          echo "Usage:"
          echo
          echo "  seed-controller apply"
          echo "  seed-controller apply-auto"
          echo "  seed-controller rollback"
          echo

          exit 2

          ;;

      esac
    '';
  };


  # ====================================================
  # MANUAL OWNER-FACING APPLY COMMAND
  # ====================================================

  seedApply = pkgs.writeShellApplication {
    name = "seed-apply";

    text = ''
      set -euo pipefail

      exec \
        /run/wrappers/bin/sudo \
        ${seedController}/bin/seed-controller \
        apply
    '';
  };


  # ====================================================
  # AUTOMATIC AGENT-FACING APPLY COMMAND
  # ====================================================

  seedApplyAuto = pkgs.writeShellApplication {
    name = "seed-apply-auto";

    text = ''
      set -euo pipefail

      exec \
        /run/wrappers/bin/sudo \
        ${seedController}/bin/seed-controller \
        apply-auto
    '';
  };


  # ====================================================
  # MANUAL ROLLBACK
  # ====================================================

  seedRollback = pkgs.writeShellApplication {
    name = "seed-rollback";

    text = ''
      set -euo pipefail

      exec \
        /run/wrappers/bin/sudo \
        ${seedController}/bin/seed-controller \
        rollback
    '';
  };


  # ====================================================
  # SHOW CURRENT RECURSIVE CONFIGURATION
  # ====================================================

  seedStatus = pkgs.writeShellApplication {
    name = "seed-status";

    runtimeInputs = with pkgs; [
      coreutils
    ];

    text = ''
      set -euo pipefail

      echo
      echo "======================================"
      echo "     CURRENT SEED DECLARATION"
      echo "======================================"
      echo


      if [ -r /var/lib/seed/runtime/generated.nix ]; then

        cat /var/lib/seed/runtime/generated.nix

      else

        echo "Runtime state has not been initialized."

      fi


      echo
    '';
  };


  # ====================================================
  # RESUME MOST RECENT CODEX SESSION
  # ====================================================

  seedResume = pkgs.writeShellApplication {
    name = "seed-resume";

    runtimeInputs = with pkgs; [
      codex
      coreutils
    ];

    text = ''
      set -euo pipefail

      WORK="/tmp/seed-work"

      export CODEX_HOME="/tmp/seed-codex"


      if [ ! -d "$WORK/.git" ]; then

        echo
        echo "No Seed workspace exists to resume."
        echo

        exit 1
      fi


      cd "$WORK"


      exec codex \
        --cd "$WORK" \
        --sandbox workspace-write \
        --ask-for-approval on-request \
        resume --last
    '';
  };


  # ====================================================
  # MAIN SEED APPLICATION
  # ====================================================

  seedApp = pkgs.writeShellApplication {
    name = "seed";

    runtimeInputs = with pkgs; [
      coreutils
      gawk
      git
      iproute2
      jq
      ncurses
      networkmanager
      pciutils
      systemd
      usbutils
      util-linux
      codex
    ];

    text = ''
      set -euo pipefail


      seed_error() {
        local rc=$?

        echo
        echo "======================================"
        echo "SEED ENCOUNTERED AN ERROR"
        echo "======================================"
        echo
        echo "Command: $BASH_COMMAND"
        echo "Line:    $LINENO"
        echo "Status:  $rc"
        echo
        echo "Press Enter to exit."

        read -r _

        exit "$rc"
      }


      trap seed_error ERR


      clear || true


      echo
      echo "======================================"
      echo "                 SEED"
      echo "======================================"
      echo
      echo "This prototype will not modify your"
      echo "physical disks."
      echo


      # ==================================================
      # 1. NETWORK
      # ==================================================

      echo "1. CONNECT TO THE INTERNET"
      echo


      if nm-online -q --timeout=5; then

        echo "Network already connected."

      else

        echo "Choose a Wi-Fi or network connection."
        echo

        nmtui

        echo
        echo "Waiting for network..."


        if ! nm-online -q --timeout=30; then

          echo
          echo "Unable to establish network connectivity."
          echo "Restart Seed to try again."

          exit 1
        fi

      fi


      echo
      echo "Network connected."
      echo


      # Give NTP a moment to establish sane time before
      # attempting TLS authentication.

      for _ in $(seq 1 5); do

        if [ "$(
          timedatectl show \
            -p NTPSynchronized \
            --value \
            2>/dev/null || true
        )" = "yes" ]; then

          break

        fi


        sleep 1

      done


      # ==================================================
      # EPHEMERAL CODEX ENVIRONMENT
      # ==================================================

      export CODEX_HOME="/tmp/seed-codex"


      mkdir -p "$CODEX_HOME"

      chmod 700 "$CODEX_HOME"


      cat > "$CODEX_HOME/config.toml" <<'EOF_CODEX'
cli_auth_credentials_store = "file"
forced_login_method = "chatgpt"
EOF_CODEX


      # --------------------------------------------------
      # Codex execution rule
      # --------------------------------------------------
      #
      # Codex remains sandboxed normally.
      #
      # The one command it may execute automatically
      # outside that sandbox is Seed's fixed
      # reconfiguration entry point.

      mkdir -p "$CODEX_HOME/rules"


      cat > "$CODEX_HOME/rules/seed.rules" <<'EOF_RULES'
prefix_rule(
    pattern = ["seed-apply-auto"],
    decision = "allow",
    justification = "Seed may invoke its fixed recursive reconfiguration controller.",
    match = [
        "seed-apply-auto",
    ],
    not_match = [
        "seed-apply",
        "seed-rollback",
    ],
)
EOF_RULES


      # ==================================================
      # 2. OWNER AUTHENTICATION
      # ==================================================

      echo "--------------------------------------"
      echo
      echo "2. SIGN IN TO CHATGPT"
      echo


      if codex login status >/dev/null 2>&1; then

        echo "Already authenticated."

      else

        echo "Seed will display a one-time"
        echo "OpenAI device-login code."
        echo

        codex login --device-auth

      fi


      echo
      echo "Authentication complete."
      echo


      # ==================================================
      # WORKSPACE
      # ==================================================

      WORK="/tmp/seed-work"


      rm -rf "$WORK"

      mkdir -p "$WORK"

      cd "$WORK"


      git init -q


      # Give Codex a writable snapshot describing the
      # current recursively acquired system state.

      if [ -r /var/lib/seed/runtime/generated.nix ]; then

        cp \
          /var/lib/seed/runtime/generated.nix \
          "$WORK/current.nix"

      else

        printf '%s\n' \
          '{ ... }: { }' \
          > "$WORK/current.nix"

      fi


      # ==================================================
      # HARDWARE DISCOVERY
      # ==================================================

      if [ -r /sys/class/dmi/id/product_name ]; then

        PRODUCT="$(
          < /sys/class/dmi/id/product_name
        )"

      else

        PRODUCT="unknown"

      fi


      if [ -r /sys/class/dmi/id/sys_vendor ]; then

        VENDOR="$(
          < /sys/class/dmi/id/sys_vendor
        )"

      else

        VENDOR="unknown"

      fi


      if [ -d /sys/firmware/efi ]; then

        BOOT_MODE="UEFI"

      else

        BOOT_MODE="BIOS"

      fi


      if [ -e /dev/tpmrm0 ] ||
         [ -e /dev/tpm0 ]; then

        TPM_PRESENT=true

      else

        TPM_PRESENT=false

      fi


      echo
      echo "Inspecting hardware..."
      echo


      # --------------------------------------------------
      # CPU
      # --------------------------------------------------

      echo "  CPU..."


      CPU_JSON="$(
        lscpu -J 2>/dev/null ||
        printf '%s\n' '{"lscpu":[]}'
      )"


      # --------------------------------------------------
      # STORAGE
      # --------------------------------------------------

      echo "  Storage..."


      BLOCK_JSON="$(
        lsblk \
          -J \
          -o NAME,SIZE,TYPE,MODEL,TRAN,RM \
          2>/dev/null ||
        printf '%s\n' '{"blockdevices":[]}'
      )"


      # --------------------------------------------------
      # PCI
      # --------------------------------------------------

      echo "  PCI devices..."


      PCI_TEXT="$(
        lspci -nn 2>/dev/null ||
        true
      )"


      PCI_JSON="$(
        printf '%s\n' "$PCI_TEXT" |
          jq -Rs \
            'split("\n") | map(select(length > 0))'
      )"


      # --------------------------------------------------
      # USB
      # --------------------------------------------------

      echo "  USB devices..."


      USB_TEXT="$(
        lsusb 2>/dev/null ||
        true
      )"


      USB_JSON="$(
        printf '%s\n' "$USB_TEXT" |
          jq -Rs \
            'split("\n") | map(select(length > 0))'
      )"


      # --------------------------------------------------
      # NETWORK
      # --------------------------------------------------

      echo "  Network interfaces..."


      NETWORK_JSON="$(
        ip -j link 2>/dev/null ||
        printf '%s\n' '[]'
      )"


      # --------------------------------------------------
      # MEMORY
      # --------------------------------------------------

      echo "  Memory..."


      MEMORY_KIB="$(
        awk \
          '/MemTotal:/ { print $2 }' \
          /proc/meminfo \
          2>/dev/null ||
        echo "unknown"
      )"


      echo
      echo "Hardware inspection complete."


      # ==================================================
      # STRUCTURED HARDWARE MANIFEST
      # ==================================================

      jq -n \
        --arg vendor "$VENDOR" \
        --arg product "$PRODUCT" \
        --arg architecture "$(uname -m)" \
        --arg kernel "$(uname -srmo)" \
        --arg boot_mode "$BOOT_MODE" \
        --arg memory_kib "$MEMORY_KIB" \
        --argjson tpm_present "$TPM_PRESENT" \
        --argjson cpu "$CPU_JSON" \
        --argjson storage "$BLOCK_JSON" \
        --argjson pci "$PCI_JSON" \
        --argjson usb "$USB_JSON" \
        --argjson network "$NETWORK_JSON" \
        '{
          system_vendor: $vendor,
          system_product: $product,
          architecture: $architecture,
          kernel: $kernel,
          boot_mode: $boot_mode,
          tpm_present: $tpm_present,
          memory_kib: $memory_kib,
          cpu: $cpu,
          storage: $storage,
          pci_devices: $pci,
          usb_devices: $usb,
          network_interfaces: $network
        }' \
        > hardware.json


      echo "Validating hardware manifest..."


      if ! jq empty hardware.json; then

        echo
        echo "Seed could not create a valid"
        echo "hardware manifest."
        echo

        cat hardware.json

        exit 1

      fi


      echo "Hardware manifest valid."


      # ==================================================
      # 3. OWNER INTENT
      # ==================================================

      echo
      echo "Preparing owner-intent interface..."


      sleep 1


      clear || true


      echo
      echo "======================================"
      echo "                 SEED"
      echo "======================================"
      echo
      echo "Hardware discovered."
      echo
      echo "3. WHAT DO YOU WANT THIS MACHINE"
      echo "   TO BECOME?"
      echo


      INTENT=""


      while [ -z "$INTENT" ]; do

        printf '> '

        IFS= read -r INTENT ||
          exit 1

      done


      echo


      # ==================================================
      # START CODEX
      # ==================================================

      PROMPT="$(
        cat <<EOF_PROMPT
You are the planning and construction intelligence for a system called Seed.

Seed turns raw computer hardware into a purpose-built computing environment
based on its owner's stated intent.

The detected physical hardware is described in:

    hardware.json

The current recursively-added NixOS declarations are in:

    current.nix

The owner said:

    $INTENT


GENERAL RULES

1. Do not partition, format, mount, unmount, erase, or write to physical disks.

2. Do not use sudo, su, run0, or any general privilege-escalation mechanism.

3. The ONLY privileged operation you are authorized to request is:

       seed-apply-auto

4. Work within the current Seed workspace except when using that explicitly
   authorized Seed reconfiguration command.

5. Read hardware.json and current.nix before making system recommendations.

6. Prefer declarative NixOS configuration over imperative machine mutation.

7. Work continuously toward the owner's stated intent. Do not require the
   owner to manually configure ordinary operating-system capabilities that
   Seed can acquire itself.


RECURSIVE CAPABILITY PROTOCOL

Seed can recursively acquire capabilities while this conversation is running.

If the owner's goal requires a system capability Seed does not currently have:

1. Read:

       current.nix
       hardware.json

2. Determine the minimum additional NixOS declarations needed.

3. Create:

       proposed.nix

   as a COMPLETE replacement for current.nix.

   Preserve all existing required declarations and add only what is needed.

4. proposed.nix must be a normal NixOS module of this form:

       { config, pkgs, lib, ... }:
       {
         ...declarations...
       }

5. Keep the proposal minimal and declarative.

6. Do not modify:

   - Seed's root account
   - Seed's owner account
   - sudo policy
   - SSH policy
   - trusted Nix users
   - the Seed controller
   - Seed authentication
   - disk partitioning
   - physical filesystem layout
   - bootloader configuration
   - Seed's recursive update mechanism

7. Briefly explain which capability is missing and what declarations you
   are adding.

8. Run exactly:

       seed-apply-auto

9. Observe the complete build and activation output.

10. If activation fails, inspect the error and correct proposed.nix rather
    than attempting another privilege-escalation mechanism.

11. If activation succeeds, reread:

       current.nix

12. Verify that the requested capability is now actually available.

13. Continue immediately toward the owner's original goal.

Do not tell the owner to exit Codex merely to apply a capability.

The proposal -> build -> activate -> verify cycle may repeat recursively as
many times as necessary.

If a desired change genuinely requires a reboot rather than live activation,
explain that limitation instead of changing bootloader or disk configuration.

Begin by responding directly to the owner's request.
EOF_PROMPT
      )"


      codex \
        --cd "$WORK" \
        --sandbox workspace-write \
        --ask-for-approval on-request \
        "$PROMPT"


      # If Codex exits normally or via Ctrl+C, return to
      # the login shell rather than recursively restarting
      # the entire Seed onboarding process.

      echo
      echo "Seed conversation ended."
      echo
      echo "You are now in the Seed maintenance shell."
      echo
      echo "Useful commands:"
      echo
      echo "  seed-resume"
      echo "  seed-status"
      echo "  seed-apply"
      echo "  seed-rollback"
      echo
    '';
  };

in
{

  # ====================================================
  # LIVE SEED FOUNDATION
  # ====================================================

  imports = [
    "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix"
  ];


  networking.hostName = "seed";


  # ====================================================
  # NIX
  # ====================================================

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];


  # ====================================================
  # HARDWARE BOOTSTRAP FLOOR
  # ====================================================

  boot.kernelPackages =
    pkgs.linuxPackages_latest;


  boot.supportedFilesystems = lib.mkForce [
    "btrfs"
    "reiserfs"
    "vfat"
    "f2fs"
    "xfs"
    "ntfs"
    "cifs"
  ];


  hardware.enableRedistributableFirmware =
    true;


  # ====================================================
  # NETWORK
  # ====================================================

  networking.networkmanager.enable =
    true;


  services.timesyncd.enable =
    true;


  # ====================================================
  # OWNER ACCOUNT
  # ====================================================

  users.users.seed = {
    isNormalUser = true;

    home = "/home/seed";

    createHome = true;

    initialHashedPassword = "!";

    extraGroups = [
      "networkmanager"
    ];
  };


  # ====================================================
  # REMOVE STANDARD INSTALLER PRIVILEGES
  # ====================================================

  users.users.nixos.initialHashedPassword =
    lib.mkForce "!";


  users.users.nixos.extraGroups =
    lib.mkForce [ ];


  users.users.root.initialHashedPassword =
    lib.mkForce "!";


  # ====================================================
  # NARROW RECONFIGURATION PRIVILEGE
  # ====================================================

  # sudo exists because the Seed controller needs a
  # controlled privilege transition.
  #
  # The seed account itself is NOT a wheel user.

  security.sudo.enable =
    lib.mkForce true;


  security.sudo.wheelNeedsPassword =
    lib.mkForce true;


  security.sudo.extraRules = [
    {
      users = [
        "seed"
      ];

      commands = [
        {
          command =
            "${seedController}/bin/seed-controller";

          options = [
            "NOPASSWD"
          ];
        }
      ];
    }
  ];


  # Codex itself is not a trusted Nix user.

  nix.settings.trusted-users =
    lib.mkForce [
      "root"
    ];


  # No inbound SSH service.

  services.openssh.enable =
    lib.mkForce false;


  # Remove stock NixOS installer help text.

  services.getty.helpLine =
    lib.mkForce "";


  # ====================================================
  # EMBED PINNED SEED SOURCE
  # ====================================================

  environment.etc."seed-source/flake.nix".source =
    ./flake.nix;


  environment.etc."seed-source/flake.lock".source =
    ./flake.lock;


  environment.etc."seed-source/seed.nix".source =
    ./seed.nix;


  environment.etc."seed-source/generated.nix".source =
    ./generated.nix;


  # ====================================================
  # INITIALIZE MUTABLE RUNTIME CONFIGURATION
  # ====================================================

  systemd.services.seed-runtime-init = {
    description =
      "Initialize mutable Seed runtime configuration";


    wantedBy = [
      "multi-user.target"
    ];


    before = [
      "getty@tty1.service"
    ];


    path = [
      pkgs.coreutils
    ];


    serviceConfig.Type =
      "oneshot";


    script = ''
      set -euo pipefail

      RUNTIME="/var/lib/seed/runtime"


      if [ ! -e "$RUNTIME/flake.nix" ]; then

        install \
          -d \
          -m 0755 \
          "$RUNTIME"


        cp -L \
          /etc/seed-source/flake.nix \
          "$RUNTIME/flake.nix"


        cp -L \
          /etc/seed-source/flake.lock \
          "$RUNTIME/flake.lock"


        cp -L \
          /etc/seed-source/seed.nix \
          "$RUNTIME/seed.nix"


        cp -L \
          /etc/seed-source/generated.nix \
          "$RUNTIME/generated.nix"


        chown \
          root:root \
          "$RUNTIME/flake.nix" \
          "$RUNTIME/flake.lock" \
          "$RUNTIME/seed.nix" \
          "$RUNTIME/generated.nix"


        chmod \
          0644 \
          "$RUNTIME/flake.nix" \
          "$RUNTIME/flake.lock" \
          "$RUNTIME/seed.nix" \
          "$RUNTIME/generated.nix"

      fi
    '';
  };


  # ====================================================
  # AUTOMATIC SEED START
  # ====================================================

  services.getty.autologinUser =
    lib.mkForce "seed";


  programs.bash.loginShellInit = ''
    if [ "$(tty 2>/dev/null || true)" = "/dev/tty1" ] &&
       [ -z "''${SEED_STARTED:-}" ]; then

      export SEED_STARTED=1

      ${seedApp}/bin/seed

      echo
      echo "Seed is no longer running."
      echo "Maintenance shell available."
      echo

    fi
  '';


  # ====================================================
  # SEED COMMANDS
  # ====================================================

  environment.systemPackages = [
    seedApp

    seedApply
    seedApplyAuto
    seedResume
    seedRollback
    seedStatus
  ];
}
