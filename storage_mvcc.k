namespace storage_mvcc;
import std;
import os;
import .internal.mvcc_crc;
struct Snapshot { found: bool = false, revision: i64 = 0, latest: i64 = 0, valid_bytes: i64 = 0, torn: bool = false }
inline fn mvcc_diagnostic(rc: i64) -> const u8[:] {
    if rc == 0 { return "ok"; } if rc == 1 { return "invalid key, revision or value"; } if rc == 2 { return "corrupt version log"; }
    if rc == 3 { return "revision must increase"; } if rc == 4 { return "repair truncated tail before appending"; }
    if rc == 5 { return "version log exceeds 16 MiB"; } return "file operation failed";
}
inline fn put32(out: u8[>..]&, n: u32) {
    let b: u8[4] = [(n >> 24) as! u8, (n >> 16) as! u8, (n >> 8) as! u8, n as! u8];
    out.append(b);
}
// KV01 | revision(8) | key bytes(4) | value bytes(4) | tombstone(1)
// | header CRC(4) | key | value | record CRC(4). All integers big-endian.
fn visible_at(data: const u8[:], key: const u8[:], at: i64, state: Snapshot&, value: u8[>..]&) -> i64, i64 {
    if key.len == 0 || key.len > 4096 || at < 0 { return 1, 0; }
    if data.len > 16777216 { return 5, 0; }
    var next = Snapshot { .. }; var pos = 0; var start = 0; var stop = 0; let klen = key.len;
    while pos < data.len {
        let h = data[pos..]; let magic = "KV01";
        for i in 4 { if i < h.len && h[i] != magic[i] { return 2, pos; } }
        if h.len < 25 { next.torn = true; break; }
        let hdr = h[..25];
        if !mvcc_crc::verify(hdr[..21], mvcc_crc::read32(hdr, 21)) || hdr[4] >= 128 || hdr[20] > 1 { return 2, pos; }
        let rev = ((hdr[4] as i64) << 56) | ((hdr[5] as i64) << 48) | ((hdr[6] as i64) << 40) | ((hdr[7] as i64) << 32) | ((hdr[8] as i64) << 24) | ((hdr[9] as i64) << 16) | ((hdr[10] as i64) << 8) | (hdr[11] as i64);
        let kl = mvcc_crc::read32(hdr, 12) as i64; let vl = mvcc_crc::read32(hdr, 16) as i64;
        if rev <= next.latest || kl == 0 || kl > 4096 || vl > 1048576 || (hdr[20] != 0 && vl != 0) { return 2, pos; }
        let end = 25 + kl + vl;
        if h.len < end + 4 { next.torn = true; break; }
        if !mvcc_crc::verify(h[..end], mvcc_crc::read32(h, end)) { return 2, pos; }
        if rev <= at && kl == klen && h[25..25 + kl] == key {
            next.found = hdr[20] == 0; next.revision = rev; start = pos + 25 + kl; stop = pos + end;
        }
        next.latest = rev; pos += end + 4;
    }
    next.valid_bytes = pos; state = next;
    value.clear(); if next.found { value.append(data[start..stop]); } return 0, pos;
}
fn commit(data: u8[>..]&, rev: i64, key: const u8[:], value: const u8[:], deleted: bool) -> i64 {
    if rev <= 0 || value.len > 1048576 || (deleted && value.len != 0) { return 1; }
    var state = Snapshot { .. }; var ignored: u8[>..] = [];
    let rc, offset = visible_at(data, key, 0, state, ignored); if rc != 0 { return rc; }
    if state.torn { return 4; } if rev <= state.latest { return 3; }
    if data.len + 29 + key.len + value.len > 16777216 { return 5; }
    var hdr: u8[25] = [0; 25];
    hdr[0] = 'K'; hdr[1] = 'V'; hdr[2] = '0'; hdr[3] = '1';
    for i in 8 { hdr[4 + i] = (rev >> (56 - i * 8)) as! u8; }
    let kl = key.len as u32; let vl = value.len as u32;
    hdr[12] = (kl >> 24) as! u8; hdr[13] = (kl >> 16) as! u8; hdr[14] = (kl >> 8) as! u8; hdr[15] = kl as! u8;
    hdr[16] = (vl >> 24) as! u8; hdr[17] = (vl >> 16) as! u8; hdr[18] = (vl >> 8) as! u8; hdr[19] = vl as! u8;
    hdr[20] = if deleted { 1 } else { 0 };
    let hcrc = mvcc_crc::checksum(hdr[..21]);
    hdr[21] = (hcrc >> 24) as! u8; hdr[22] = (hcrc >> 16) as! u8; hdr[23] = (hcrc >> 8) as! u8; hdr[24] = hcrc as! u8;
    let c1 = mvcc_crc::update(hcrc, hdr[21..25]);
    let c2 = mvcc_crc::update(c1, key);
    let crc = mvcc_crc::update(c2, value);
    let tail: u8[4] = [(crc >> 24) as! u8, (crc >> 16) as! u8, (crc >> 8) as! u8, crc as! u8];
    data.append(hdr); data.append(key); data.append(value); data.append(tail); return 0;
}
fn recover(path: const u8[:], key: const u8[:], at: i64, state: Snapshot&, value: u8[>..]&) -> i64, i64 {
    let id = os_reader::open(path); if id == 0 { return 6, 0; } defer os_reader::close(id);
    var data: u8[>..] = []; loop {
        let n = os_reader::read(id, data, 65536); if n < 0 { return 6, 0; } if n == 0 { break; }
        if data.len > 16777216 { return 5, 0; }
    }
    return visible_at(data, key, at, state, value);
}
