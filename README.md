# seed-v0

A minimal ISO to generate a 100% bespoke system from scratch.

# Instructions

***Note:** Everything in this repository was 100% generated with OpenAI (lo siento [@MatthewCroughan](https://github.com/matthewcroughan))*

## Build and Flash the Seed ISO

These instructions assume the Seed repository already contains:

```text
flake.nix
flake.lock
seed.nix
generated.nix
```

### 0. Prerequisites

#### Install Nix

The computer used to **build the Seed ISO must have Nix installed**.

Check whether Nix is already available:

```bash
nix --version
```

If this returns a Nix version, continue to the next section.

If Nix is not installed, install it before proceeding. See the official Nix installation instructions:

```text
https://nixos.org/download/
```

These instructions explicitly enable the `nix-command` and `flakes` experimental features when needed, so they do not need to be enabled globally in your Nix configuration.

#### Enable OpenAI Device-Code Authentication

Seed uses Codex's device-code authentication flow so that a headless Seed environment can authenticate with your ChatGPT account without requiring a web browser on the Seed machine itself.

OpenAI currently describes device-code authentication as a beta feature. For a personal ChatGPT account, **device code login must first be enabled in your ChatGPT security settings**.

Before building or booting Seed:

1. Sign in to ChatGPT.
2. Open **Settings**.
3. Open your **Security** settings.
4. Enable **device code login**.

For managed ChatGPT workspaces, a workspace administrator may instead need to enable device-code login through the workspace permissions.

Seed later invokes:

```bash
codex login --device-auth
```

Codex will display a URL and a one-time code. Open the URL on another device with a browser, sign in to ChatGPT, and enter the displayed code.

---

### 1. Validate the Flake

From the Seed repository directory:

```bash
nix \
  --extra-experimental-features 'nix-command flakes' \
  flake check
```

If this command reports an error, fix the error before continuing.

---

### 2. Validate the Runtime Configuration

Confirm that the recursively reconfigurable Seed runtime evaluates successfully:

```bash
nix \
  --extra-experimental-features 'nix-command flakes' \
  eval \
  .#nixosConfigurations.seed-runtime.config.system.build.toplevel.drvPath
```

A successful result should return a Nix derivation path similar to:

```text
/nix/store/...-nixos-system-seed-....drv
```

---

### 3. Build the Seed ISO

Build the bootable ISO:

```bash
nix \
  --extra-experimental-features 'nix-command flakes' \
  build \
  .#nixosConfigurations.seed.config.system.build.isoImage
```

When the build completes, Nix creates a `result` symlink in the repository.

---

### 4. Locate the ISO

Run:

```bash
ls -lh result/iso/
```

You should see one `.iso` file, for example:

```text
nixos-minimal-26.11.20260816.e5bdc4a-x86_64-linux.iso
```

The exact filename may vary depending on the pinned Nixpkgs revision.

For the following commands, the ISO can be referenced generically as:

```bash
result/iso/*.iso
```

---

### 5. Optionally Record the ISO Hash

Calculate the SHA-256 hash:

```bash
sha256sum result/iso/*.iso
```

This gives you an identifier for the exact ISO you are about to flash.

---

### 6. Insert and Identify the USB Stick

Insert a USB stick that you are willing to erase completely.

Then run:

```bash
lsblk -o NAME,SIZE,MODEL,TRAN,MOUNTPOINTS
```

Example:

```text
NAME         SIZE MODEL             TRAN MOUNTPOINTS
sda         57.8G USB Flash Drive  usb
├─sda1       3.6G
└─sda2         3M
nvme0n1     931.5G CT1000P3SSD8   nvme
├─nvme0n1p1   512M                      /boot
├─nvme0n1p2   899G                      /
└─nvme0n1p3    32G                      [SWAP]
```

In this example:

```text
/dev/sda       = USB stick
/dev/nvme0n1   = internal SSD
```

**Always identify the USB device again before flashing. Do not assume it will always be `/dev/sda`.**

---

### 7. Unmount the USB Partitions

If the USB is `/dev/sda`, run:

```bash
sudo umount /dev/sda* 2>/dev/null || true
```

Replace `/dev/sda` with the actual USB device identified above.

If desired, verify once more:

```bash
lsblk -o NAME,SIZE,MODEL,TRAN,MOUNTPOINTS
```

---

### 8. Flash Seed to the USB

> **WARNING:** This command overwrites the entire destination device. Specifying the wrong `of=` device can destroy the contents of another disk.

If the USB device is `/dev/sda`:

```bash
sudo dd \
  if=$(echo result/iso/*.iso) \
  of=/dev/sda \
  bs=4M \
  status=progress \
  conv=fsync
```

Replace `/dev/sda` with the actual USB device if necessary.

Use the **whole USB device**:

```text
/dev/sda
```

not an individual partition:

```text
/dev/sda1
```

---

### 9. Flush Pending Writes

After `dd` finishes:

```bash
sync
```

Wait for the command to return before removing the USB or shutting down.

---

### 10. Inspect the Flashed USB

Optionally check the resulting device layout:

```bash
lsblk -o NAME,SIZE,MODEL,TRAN,MOUNTPOINTS
```

The partition layout may now differ because the Seed ISO's filesystem structure has been written to the USB.

---

### 11. Boot From Seed

Leave the USB inserted and shut down the target computer:

```bash
sudo poweroff
```

Power the computer back on and open its firmware boot menu.

Common boot-menu keys include:

```text
F12
F10
F9
Esc
```

Choose the USB device.

If both legacy and UEFI entries are available, prefer the UEFI entry:

```text
UEFI: USB Flash Drive
```

If the machine refuses to boot the image with Secure Boot enabled, try:

```text
UEFI:         enabled
Secure Boot:  disabled
```

There is normally no reason to disable UEFI itself.

---

### 12. Connect Seed to the Internet

Seed should boot to:

```text
======================================
                 SEED
======================================

1. CONNECT TO THE INTERNET
```

If an Internet connection is not already available, Seed will present the network configuration interface.

Select the appropriate Wi-Fi network and enter its password.

Seed should then report:

```text
Network connected.
```

---

### 13. Sign In to ChatGPT

Seed should next display:

```text
2. SIGN IN TO CHATGPT
```

It invokes:

```bash
codex login --device-auth
```

Codex will display a device-login URL and one-time code.

On another computer or phone:

1. Open the displayed URL.
2. Sign in to your ChatGPT account.
3. Enter the one-time code shown by Seed.
4. Complete authentication.

Seed should then report:

```text
Authentication complete.
```

---

### 14. Hardware Discovery

Seed automatically inspects the machine's hardware.

You should see output resembling:

```text
Inspecting hardware...

  CPU...
  Storage...
  PCI devices...
  USB devices...
  Network interfaces...
  Memory...

Hardware inspection complete.
Validating hardware manifest...
Hardware manifest valid.
```

Seed writes the resulting hardware description to:

```text
/tmp/seed-work/hardware.json
```

That file becomes part of the context available to Codex.

---

### 15. Declare What the Machine Should Become

Seed should finally display:

```text
======================================
                 SEED
======================================

Hardware discovered.

3. WHAT DO YOU WANT THIS MACHINE
   TO BECOME?

>
```

At this point, describe the desired purpose of the computer in natural language.

Seed provides Codex with:

```text
owner intent
+
detected hardware
+
current Seed capabilities
```

Codex can then reason about the environment required to satisfy that intent.

---

### Voice Recorder Demo

A useful demonstration of Seed's recursive capability system is:

```text
Turn this laptop into a graphical voice recorder.

The final machine should present a very simple graphical
interface with one large Record button.

It must use this laptop's actual microphone and speakers.

Do not install a traditional desktop environment unless
you determine that one is genuinely necessary.

Recursively add whatever system capabilities you need,
apply those changes yourself, test them, and continue
until you can launch the working graphical application.
```

The intended recursive flow is:

```text
owner intent
      ↓
Codex
      ↓
detect missing capability
      ↓
write proposed.nix
      ↓
Seed reconfiguration controller
      ↓
Nix build
      ↓
nixos-rebuild test
      ↓
new capability becomes available
      ↓
Codex verifies it
      ↓
continue toward original intent
```

This cycle can repeat as Seed discovers that it needs additional capabilities to fulfill the owner's request.

Because the current prototype activates recursive configurations for the live session rather than replacing the USB's boot image, rebooting returns the machine to the original Seed environment.
