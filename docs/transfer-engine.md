# Transfer engine

## Protocol (v1)

TCP, default port 47475. A frame is a 4-byte big-endian length + UTF-8 JSON.
File bytes travel raw between frames.

```
sender  -> offer   {id, senderId, senderName, files:[{path,size}]}
receiver-> accept | reject
sender  -> file {index,size}  <raw bytes>  fileEnd {index,sha256}   (per file)
receiver-> result {ok, failures[]}
```

Discovery: UDP broadcast on port 47474 every 2 s by devices with Receive on.

## Guarantees (and tests)

- Receiver approval before any byte is stored
- Paths validated with `safeJoin` before accepting an offer (no `..`, no absolute paths)
- Files land in `.sf_partial/` and move into place only after SHA-256 matches
- Sender reports *completed* only after the receiver confirms verification
- Duplicates are renamed `name (1).ext`; nothing is overwritten
- Frame size limits, file-count limit, timeouts on handshake

## Not implemented

Encryption, authentication, byte-level resume, background service, bandwidth
control, multiple simultaneous files, folder sending.
