import std;
import storage_mvcc from "..";
import os;
fn main() {
    let path = str("mvcc-", random_seed()); var data = str("");
    assert(storage_mvcc::commit(data, 1, "node", "old", false) == 0);
    let boundary = data.len; var payload = str(""); for i in 8201 { payload.push((i % 256) as u8); }
    assert(storage_mvcc::commit(data, 3, "node", payload, false) == 0);
    var snap = storage_mvcc::Snapshot { .. }; var value = str("");
    for i in 32 {
        let cut = if i == 0 { 4096 } else if i == 1 { 8192 } else { boundary + 1 + (random_seed() % ((data.len - boundary - 1) as u64)) as i64 };
        assert(write_file(path, data[..cut]));
        let rc, pos = storage_mvcc::recover(path, "node", 3, snap, value);
        assert(rc == 0 && pos == boundary && snap.torn && snap.latest == 1 && value[..] == "old");
        var broken = str(data[..cut]); assert(storage_mvcc::commit(broken, 4, "node", "", true) == 4 && broken[..] == data[..cut]);
    }
    assert(write_file_atomic(path, data)); let ok, n = storage_mvcc::recover(path, "node", 3, snap, value);
    assert(ok == 0 && n == data.len && !snap.torn && snap.revision == 3 && value[..] == payload[..]);
    for page in 3 {
        var bad = str(data); bad[4096 * page + 1] ^= 1; assert(write_file(path, bad));
        let rc, pos = storage_mvcc::recover(path, "node", 1, snap, value);
        assert(rc == 2 && pos == (if page == 0 { 0 } else { boundary }) && snap.revision == 3 && value[..] == payload[..]);
    }
    assert(delete_file(path) && storage_mvcc::mvcc_diagnostic(2) == "corrupt version log");
    assert(storage_mvcc::commit(data, 4, "node", "", true) == 0);
    assert(storage_mvcc::commit(data, 4, "node", "new", false) == 3);
    assert(storage_mvcc::commit(data, 5, "node", "x", true) == 1);
    assert(storage_mvcc::commit(data, 9223372036854775807, "node", "", false) == 0);
    let r, a = storage_mvcc::visible_at(data, "node", 4, snap, value); assert(r == 0 && !snap.found && snap.revision == 4 && value.len == 0);
    let s, b = storage_mvcc::visible_at(data, "node", 9223372036854775807, snap, value); assert(s == 0 && snap.found && snap.revision == 9223372036854775807 && value.len == 0);
    for rc in 7 { assert(storage_mvcc::mvcc_diagnostic(rc).len > 0); }
    print("E2E OK");
}
