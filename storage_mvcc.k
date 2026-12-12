namespace storage_mvcc;
import std;
import os;
import .internal.mvcc_crc;
struct Snapshot { found: bool = false, revision: i64 = 0, latest: i64 = 0, valid_bytes: i64 = 0, torn: bool = false }
fn mvcc_diagnostic(rc: i64) -> const u8[:] {
    if rc == 0 { return "ok"; } if rc == 1 { return "invalid key, revision or value"; } if rc == 2 { return "corrupt version log"; }
    if rc == 3 { return "revision must increase"; } if rc == 4 { return "repair truncated tail before appending"; }
    if rc == 5 { return "version log exceeds 16 MiB"; } return "file operation failed";
}
fn put32(out: u8[>..]&, n: u32) {
    for i in 4 { out.push((n >> (24 - 8 * i)) as! u8); }
}
// KV01 | revision(8) | key bytes(4) | value bytes(4) | tombstone(1)
// | header CRC(4) | key | value | record CRC(4). All integers big-endian.
fn visible_at(data: const u8[:], key: const u8[:], at: i64, state: Snapshot&, value: u8[>..]&) -> i64, i64 {
    if key.len == 0 || key.len > 4096 || at < 0 { return 1, 0; }
    if data.len > 16777216 { return 5, 0; }
    var next = Snapshot { .. }; var pos = 0; var start = 0; var stop = 0;
    while pos < data.len {
        let h = data[pos..]; let magic = "KV01";
        for i in 4 { if i < h.len && h[i] != magic[i] { return 2, pos; } }
        if h.len < 25 { next.torn = true; break; }
        if !mvcc_crc::verify(h[..21], mvcc_crc::read32(h, 21)) || h[4] >= 128 || h[20] > 1 { return 2, pos; }
        var rev = 0; for i in 8 { rev = (rev << 8) | h[4 + i]; }
        let kl = mvcc_crc::read32(h, 12) as i64; let vl = mvcc_crc::read32(h, 16) as i64;
        if rev <= next.latest || kl == 0 || kl > 4096 || vl > 1048576 || (h[20] != 0 && vl != 0) { return 2, pos; }
        let end = 25 + kl + vl;
        if h.len < end + 4 { next.torn = true; break; }
        if !mvcc_crc::verify(h[..end], mvcc_crc::read32(h, end)) { return 2, pos; }
        if rev <= at && h[25..25 + kl] == key {
            next.found = h[20] == 0; next.revision = rev; start = pos + 25 + kl; stop = pos + end;
        }
        next.latest = rev; pos += end + 4;
    }
    next.valid_bytes = pos; state = next;
    value.clear(); if next.found { value.append(data[start..stop]); } return 0, pos;
}
fn commit(data: u8[>..]&, rev: i64, key: const u8[:], value: const u8[:], deleted: bool) -> i64 {
    if rev <= 0 || value.len > 1048576 || (deleted && value.len != 0) { return 1; }
    var state = Snapshot { .. }; var ignored = str("");
    let rc, offset = visible_at(data, key, 0, state, ignored); if rc != 0 { return rc; }
    if state.torn { return 4; } if rev <= state.latest { return 3; }
    if data.len + 29 + key.len + value.len > 16777216 { return 5; }
    var entry = str("KV01"); for i in 8 { entry.push((rev >> (56 - i * 8)) as! u8); }
    put32(entry, key.len as u32); put32(entry, value.len as u32); entry.push(if deleted { 1 } else { 0 });
    let header = mvcc_crc::checksum(entry); put32(entry, header); entry.append(key); entry.append(value);
    let crc = mvcc_crc::checksum(entry); put32(entry, crc); data.append(entry); return 0;
}
fn recover(path: const u8[:], key: const u8[:], at: i64, state: Snapshot&, value: u8[>..]&) -> i64, i64 {
    let id = os_reader::open(path); if id == 0 { return 6, 0; } defer os_reader::close(id);
    var data = str(""); loop {
        let n = os_reader::read(id, data, 65536); if n < 0 { return 6, 0; } if n == 0 { break; }
        if data.len > 16777216 { return 5, 0; }
    }
    return visible_at(data, key, at, state, value);
}
