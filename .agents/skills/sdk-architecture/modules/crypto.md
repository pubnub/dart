# Crypto guide

`crypto/` implements message and file encryption. `CryptoModule` encrypts with one default cryptor and decrypts with whichever registered cryptor the payload header names. The contracts `ICryptoModule`, `ICryptor`, `EncryptedData`, and `CryptoException` live in `core/crypto/crypto.dart`. Consumers import `package:pubnub/crypto.dart`.

## Key files

| File | Contents |
| --- | --- |
| `crypto/crypto.dart` | `CryptoModule`: `encrypt` / `decrypt`, `*WithKey`, and `*FileData`. Factories `CryptoModule.aesCbcCryptoModule(cipherKey)` (recommended) and `CryptoModule.legacyCryptoModule(cipherKey)` (`@Deprecated`). |
| `crypto/cryptorHeader.dart` | `CryptorHeader`: the `PNED` sentinel, version, 4-byte cryptor identifier, and metadata length. |
| `crypto/aesCbcCryptor.dart` | `AesCbcCryptor`, identifier `ACRH`. |
| `crypto/legacyCryptor.dart` | `LegacyCryptor` (identifier `''`, `@Deprecated`) and `LegacyCryptoModule`, the default when no crypto is configured. |
| `crypto/aes_gcm_cryptor.dart` | `AesGcmCryptor`, identifier `ACGM`. **Decrypt-only**, `@nodoc`, and not exported. |
| `crypto/cryptoConfiguration.dart` | `CryptoConfiguration`. `useRandomInitializationVector` is `@Deprecated`. |
| `crypto/encryption_mode.dart` | `EncryptionMode` and its extension. |

## How it fits

- `PubNub(...)` (`pubnub/lib/src/default.dart`) uses `CryptoModule.legacyCryptoModule(cipherKey)` when the default keyset has a `cipherKey`, otherwise `LegacyCryptoModule()`. A `crypto:` argument overrides both.
- Callers:
  - Encrypt: publish (`dx/publish/publish.dart`) and Files (`dx/files/files.dart`).
  - Decrypt: the subscribe loop (`subscribe/subscribe_loop/subscribe_loop.dart`), history (`dx/channel/channel_history.dart`, `dx/batch/batch.dart`), and Files.
- Every caller gates on `keyset.cipherKey != null || core.crypto is CryptoModule`. So a custom `ICryptoModule` that does not extend `CryptoModule` is silently ignored, and `LegacyCryptoModule.encrypt` / `decrypt` are never reached.
- `CryptoModule.encryptWithKey`, `decryptWithKey`, `encryptFileData` and `decryptFileData` always delegate to `legacyCryptoModule` (`crypto/crypto.dart`). A per-keyset or per-call `cipherKey` therefore writes the legacy, headerless format, even under `aesCbcCryptoModule`.
- Header format: `CryptoModule.encrypt` writes `PNED` + version + identifier + metadata, followed by the ciphertext. When the cryptor returns empty metadata (legacy), it returns the raw ciphertext with **no** header. Data without a header is legacy data and goes to the cryptor with identifier `''`.
- Both factories register all three cryptors for decryption, so a client decrypts data written by any of them. `LegacyCryptoModule` tries `AesGcmCryptor.tryDecrypt` first, then legacy decryption.

## Invariants

- Never document or expose AES-GCM **encryption**. `AesGcmCryptor.encrypt` throws `CryptoException`. Its only purpose is to read `ACGM` payloads produced by other PubNub SDKs.
- Keep error messages opaque, for example `'decryption error'`. Distinguishable failure messages create a padding or authentication oracle. Log the underlying cause instead.
- Throw `CryptoException` for every crypto failure, including a malformed `PNED` header. Never let `RangeError` or `FormatException` escape.
- Cryptor identifiers are a cross-SDK wire format. Do not change existing ones; a new cryptor needs a new 4-character identifier agreed across SDKs.
- Do not rename the camelCase files here; `pubnub/lib/crypto.dart` and tests import them by path.

## Deprecations in force

`CryptoModule.legacyCryptoModule`, `LegacyCryptor`, `Keyset(cipherKey:)`, and `CryptoConfiguration.useRandomInitializationVector`. Inside the package, their uses carry the one permitted analyzer suppression (see [coding-standards](../coding-standards.md)). New code and snippets use `CryptoModule.aesCbcCryptoModule`.

## Adding a cryptor

1. Implement `ICryptor` with a fixed `identifier` and `EncryptedData` metadata.
2. Register it in the decrypt list of both `CryptoModule` factories, and make it the default cryptor only in a new factory.
3. Export it from `pubnub/lib/crypto.dart` only once encryption is supported and announced.
4. Test with known-answer vectors from the cross-SDK specification, in the table style of `pubnub/test/unit/crypto/aes_gcm_cryptor_test.dart` with a `reason:` on each `expect`. Also add round-trip, wrong-key, truncated, and malformed-header cases.
5. Metadata of 225 to 254 bytes is a known edge case. `CryptorHeaderV1.length` switches to the 3-byte length at `< 225`, while the header bytes switch at `< 255` (`crypto/cryptorHeader.dart`). Keep new metadata under 225 bytes, or fix both and add a test.
