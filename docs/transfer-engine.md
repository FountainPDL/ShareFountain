# Transfer engine

## Protocol v3 (encrypted, with device identity)

TCP, default port 47475.

```
client -> "SFv3" + client X25519 public key (32 bytes)
server -> server X25519 public key (32 bytes)
both   -> HKDF-SHA256: client->server key, server->client key, 6-digit code
then encrypted records: [4-byte length][ciphertext + 16-byte tag]
   plaintext = [type byte][payload]   type 1 = JSON control, 2 = file data
```

Application messages (inside records):

```
both    -> identity {key, sig}   (client first; Ed25519 signature over the
                                  transcript: both ephemeral keys + role)
sender  -> offer   {id, senderId, senderName, files:[{path,size}]}
receiver-> accept | reject
sender  -> file {index,size}  <data records>  fileEnd {index,sha256}   (per file)
receiver-> result {ok, failures[]}
```

Discovery: UDP broadcast on 47474 every 2 s by devices with Receive on
(`proto: 3` required).

## Guarantees (each has a test)

- Confidentiality and integrity on the wire; tampering anywhere is detected
- Same security code on both ends of an untampered connection
- Identity proofs bind to one connection: replayed, wrong-role, malformed or
  bit-flipped proofs are rejected
- Receiver approval before any byte is stored
- Unsafe paths rejected before accepting an offer
- Files land in `.sf_partial/` and move into place only after SHA-256 matches
- Sender reports *completed* only after the receiver confirms verification
- Duplicates renamed `name (1).ext`; nothing overwritten

## Not implemented

Byte-level resume, background service,
bandwidth control, parallel files, folder sending.
