# OmniMesh Node

**Public worker-only distribution.** This repository provides installers and release binaries for joining a trusted OmniMesh compute Host. It does not contain the Host desktop application or Host source code.

## Two-step join

1. Start the Host on the computer you control.
2. On the worker laptop, run one command.

### Windows PowerShell
```powershell
irm https://raw.githubusercontent.com/PSP-YN/OmniMesh-Node/main/join.ps1 | iex
```

### Linux / macOS
```bash
curl -fsSL https://raw.githubusercontent.com/PSP-YN/OmniMesh-Node/main/join.sh | bash
```

The installer downloads the latest matching worker binary, discovers the Host, and prompts for its pairing code. If UDP discovery is blocked, enter the Host's reachable IP and TCP port when prompted. Keep the terminal open while sharing compute; Ctrl+C stops the node.

## Website and downloads

- Website: https://psp-yn.github.io/OmniMesh-Node/
- Latest worker release: https://github.com/PSP-YN/OmniMesh-Node/releases/latest

## Network and security

- Use a trusted private LAN or private VPN (such as a private Tailscale network).
- Current transport is plaintext TCP; do not expose the Host port to the public internet.
- Pairing code is required and is not broadcast in discovery beacons.
- Worker resource usage is bounded by a Balanced thread cap, not a hard CPU percentage or RAM quota.
- Current workloads are CPU-based. GPU acceleration and distributed AI inference are not implemented.

## License

PolyForm Noncommercial 1.0.0. Personal, educational, academic and other noncommercial use is permitted. Commercial use, paid hosted compute services, and monetized compute pooling are not permitted under this license. Read [LICENSE](LICENSE) before use.

Host software and orchestration source remain in the private OmniMesh repository.
