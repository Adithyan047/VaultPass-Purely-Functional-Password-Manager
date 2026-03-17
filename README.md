# VaultPass 🔐

> A purely functional, AES-256 encrypted password manager built in Haskell.

```
  ██╗   ██╗ █████╗ ██╗   ██╗██╗  ████████╗██████╗  █████╗ ███████╗███████╗
  ██║   ██║██╔══██╗██║   ██║██║  ╚══██╔══╝██╔══██╗██╔══██╗██╔════╝██╔════╝
  ██║   ██║███████║██║   ██║██║     ██║   ██████╔╝███████║███████╗███████╗
  ╚██╗ ██╔╝██╔══██║██║   ██║██║     ██║   ██╔═══╝ ██╔══██║╚════██║╚════██║
   ╚████╔╝ ██║  ██║╚██████╔╝███████╗██║   ██║     ██║  ██║███████║███████║
    ╚═══╝  ╚═╝  ╚═╝ ╚═════╝ ╚══════╝╚═╝   ╚═╝     ╚═╝  ╚═╝╚══════╝╚══════╝

  Purely Functional Password Manager  |  AES-256-CBC  |  Haskell
```

---

## What is VaultPass?

VaultPass is a **command-line password manager** that stores your credentials in a locally encrypted vault file. It is written entirely in **Haskell** using purely functional programming principles.

- 🔒 **AES-256-CBC encryption** — industry-standard encryption for your vault
- 🔑 **PBKDF2-SHA256 key derivation** — 100,000 iterations to resist brute-force attacks
- 🏠 **100% local** — your passwords never leave your machine
- ✅ **No master password storage** — it is used only to derive the key at runtime
- ⚡ **Interactive REPL** — simple terminal interface with instant feedback

---

## Features

| Command | Description |
|---|---|
| `add <service> <username> <password> [notes]` | Add a new credential entry |
| `get <service>` | Retrieve a stored entry |
| `list` / `ls` | List all stored services alphabetically |
| `update <service> <username> <password> [notes]` | Update an existing entry |
| `delete <service>` / `del` | Delete an entry |
| `changepassword` / `cpwd` | Change the master password |
| `help` / `h` | Show help menu |
| `quit` / `exit` / `q` | Lock vault and exit |

---

## Project Structure

```
vaultpass/
├── app/
│   └── Main.hs              -- Entry point
├── src/
│   └── VaultPass/
│       ├── Types.hs          -- Core data types (ADTs)
│       ├── Crypto.hs         -- AES-256, PBKDF2, Base64
│       ├── Vault.hs          -- Pure vault operations
│       ├── Storage.hs        -- File I/O and JSON serialization
│       └── CLI.hs            -- REPL, command parsing, rendering
├── test/
│   └── Spec.hs               -- Test suite (HSpec)
└── vaultpass.cabal
```

---

## Getting Started

### Prerequisites

Install the Haskell toolchain via [GHCup](https://www.haskell.org/ghcup/):

**Linux / macOS:**
```bash
curl --proto '=https' --tlsv1.2 -sSf https://get-ghcup.haskell.org | sh
```

**Windows (PowerShell — run as Administrator):**
```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
irm https://www.haskell.org/ghcup/sh/bootstrap-haskell.ps1 | iex
```

Verify installation:
```bash
ghc --version    # GHC 9.x
cabal --version  # Cabal 3.x
```

---

### Installation

**1. Clone the repository:**
```bash
git clone https://github.com/yourusername/vaultpass.git
cd vaultpass
```

**2. Set up the folder structure:**
```
vaultpass/
├── app/Main.hs
├── src/VaultPass/{Types,Crypto,Vault,Storage,CLI}.hs
└── vaultpass.cabal
```

**3. Build the project:**
```bash
cabal update
cabal build
```

**4. Run:**
```bash
cabal run vaultpass
```

---

## Usage

```
Enter master password: ••••••••

New vault created. No entries yet.

  Commands:
    add <service> <username> <password> [notes]     -- Add a new entry
    get <service>                                   -- Retrieve an entry
    list  (or ls)                                   -- List all services
    update <service> <username> <password> [notes]  -- Update entry
    delete <service>  (or del)                      -- Delete an entry
    changepassword  (or changepwd, cpwd)            -- Change master password
    help  (or h)                                    -- Show this help
    quit  (or exit, q)                              -- Lock & exit
```

### Example Session

```
vaultpass> add github john@email.com ghp_secret123 work account
[OK] Entry added for: github

vaultpass> add gmail john@gmail.com mypassword personal

vaultpass> list

--- Stored Services ---
1. github               john@email.com
2. gmail                john@gmail.com
-----------------------

vaultpass> get github

  Service  : github
  Username : john@email.com
  Password : ghp_secret123
  Notes    : work account

vaultpass> changepassword

[Change Master Password]
Enter current master password: ••••••••
Enter new master password:     ••••••••
Confirm new master password:   ••••••••
[OK] Master password changed successfully!

vaultpass> quit

Vault locked. Goodbye.
```

---

## How Encryption Works

```
Master Password + Random Salt
         │
         ▼
  PBKDF2-SHA256 (100,000 iterations)
         │
         ▼
    32-byte AES Key
         │
         ▼
  AES-256-CBC Encrypt (Random IV + PKCS#7 padding)
         │
         ▼
  Base64(salt) + Base64(IV) + Base64(ciphertext)
         │
         ▼
    ~/.vaultpass/vault.json
```

A **fresh salt and IV are generated on every save**, so the vault file changes with every write — even if the content has not changed.

---

## Vault File Location

The encrypted vault is stored at:

| OS | Path |
|---|---|
| Linux / macOS | `~/.vaultpass/vault.json` |
| Windows | `C:\Users\<YourName>\.vaultpass\vault.json` |

The vault file is a JSON object with three base64-encoded fields: `salt`, `iv`, and `cipher`. Without the master password, it is unreadable.

---

## Haskell Concepts Demonstrated

| Concept | Where Used |
|---|---|
| **Algebraic Data Types** | `Types.hs` — `VaultEntry`, `VaultError`, `Command` |
| **Pure functions** | `Vault.hs` — zero IO, fully referentially transparent |
| **Either for error handling** | `Vault.hs`, `Storage.hs` — no exceptions |
| **IO Monad** | `CLI.hs`, `Storage.hs` — explicit side-effect boundary |
| **Pattern matching** | `CLI.hs` — command dispatch, error handling |
| **Typeclasses + deriving** | `Types.hs` — `Generic`, `FromJSON`, `ToJSON` |
| **Higher-order functions** | `Vault.hs` — `map`, `filter`, `find` |
| **Tail recursion** | `CLI.hs` — the REPL loop |
| **Guards** | `Vault.hs` — input validation in `makeEntry` |

---

## Dependencies

```
cryptonite        >= 0.30   -- AES-256, PBKDF2-SHA256
memory            >= 0.18   -- ByteArray utilities
aeson             >= 2.0    -- JSON serialization
bytestring        >= 0.11   -- ByteString operations
text              >= 1.2    -- Text type
base64-bytestring >= 1.2    -- Base64 encoding
directory         >= 1.3    -- File system operations
filepath          >= 1.4    -- Path manipulation
```

---

## Security Notes

> ⚠️ **The master password cannot be recovered if forgotten.** There is no back door — this is by design.

- The master password is **never stored** anywhere on disk
- Each save generates a **new random salt and IV**, so the vault file is always unique
- PBKDF2 with **100,000 iterations** makes brute-force attacks computationally expensive
- The vault is **AES-256-CBC encrypted** — the same standard used by governments and financial institutions
- Passwords are **displayed in the terminal** when retrieved — be mindful of who can see your screen

---

## Future Improvements

- [ ] Password generator command
- [ ] Copy password to clipboard without displaying it
- [ ] Search entries by partial service name
- [ ] HSpec / QuickCheck unit tests for `Vault.hs`
- [ ] CSV import from other password managers
- [ ] TUI interface using the Brick library

---

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.

---

## Author

**23CSE212** — Amrita School of Engineering
Department of Computer Science & Engineering

---

> *"Make illegal states unrepresentable."* — Yaron Minsky
>
> VaultPass is built on this principle — the Haskell type system prevents entire classes of bugs at compile time.
