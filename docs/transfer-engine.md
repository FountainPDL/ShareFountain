# Transfer engine

## Protocol v4 (encrypted, device identity, resumable)

TCP, default port 47475.

```
client -> "SFv3" + client X25519 public key (32 bytes)      handshake format
server -> server X25519 public key (32 bytes)
both   -> HKDF-SHA256: client->server key, server->client key, 6-digit code
then encrypted records: [4-byte length][ciphertext + 16-byte tag]
   plaintext = [type byte][payload]   type 1 = JSON control, 2 = file data
```

Messages inside the records:

```
both     identity {key, sig}      Ed25519 signature over the transcript
sender   offer {id, resumeId, senderName, files:[{path,size}]}
receiver accept {have:[bytes already held per file]} | reject | done
sender   file {index,size[,start,prefixSha256]}  <data records>  fileEnd {sha256}
receiver ack {start}              only when start > 0
receiver result {ok, failures[]}
```

Discovery: UDP broadcast on 47474 every 2 s by devices with Receive on
(`proto: 4` required).

## Resume and reconnect

- `resumeId` is the sender's session id and stays the same across reconnects.
- The receiver keeps received bytes in
  `.sf_partial/<sender id 16 hex>_<resumeId>/` when a connection drops, and
  reports how much it holds (`have`).
- To continue, the sender hashes the first `have` bytes of its file and sends
  that as `prefixSha256`; the receiver hashes its own bytes and answers
  `ack start=have` (continue) or `ack start=0` (mismatch: restart that file).
  The final `fileEnd` hash always covers the whole file.
- Partials are bound to the sender's proven identity and to the exact file
  list (a different list wipes them). A new connection for the same transfer
  takes over from a stale one so two handlers never write the same file.
- The sender reconnects up to 3 times (2 s apart). A transfer the user already
  accepted is not asked again for 15 minutes. After that, or if attempts run
  out, the state is "Interrupted" and Retry continues from the same point.
- Abandoned partials are deleted after 3 days.
- If the sender missed the final result, a repeat offer of the same finished
  transfer gets `done` instead of a second copy.

## Guarantees (each has a test)

- Confidentiality and integrity on the wire; tampering anywhere is detected
- Same security code on both ends of an untampered connection
- Identity proofs bind to one connection
- Receiver approval before any byte is stored
- Unsafe paths rejected before accepting an offer
- Nothing is placed until every file's SHA-256 matched (all or nothing)
- Resume sends only what is missing; a changed source file restarts
- Sender reports *completed* only after the receiver confirms verification
- Duplicates renamed `name (1).ext`; nothing overwritten

## Not implemented

Background service, bandwidth control, parallel files, encryption of partial
data at rest, QR pairing.
