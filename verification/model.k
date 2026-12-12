import std;
import storage_mvcc from "..";
fn law(index: i64, expected: bool, actual: bool, post: bool) {
    print(index, " ", if expected { 1 } else { 0 }, " ", if actual { 1 } else { 0 }, " ", if post { 1 } else { 0 });
}
fn main() {
    var log = str(""); var k = 0;
    assert(storage_mvcc::commit(log, 1, "a", "A", false) == 0);
    assert(storage_mvcc::commit(log, 3, "b", "", false) == 0);
    assert(storage_mvcc::commit(log, 5, "a", "", true) == 0);
    assert(log.len == 91);
    for cut in 92 { for at in 7 { for id in 2 {
        var state = storage_mvcc::Snapshot { .. }; var out = str("x");
        let rc, pos = storage_mvcc::visible_at(log[..cut], if id == 0 { "a" } else { "b" }, at, state, out);
        let high = if cut == 91 { 5 } else if cut >= 61 { 3 } else if cut >= 31 { 1 } else { 0 };
        let end = if high == 5 { 91 } else if high == 3 { 61 } else if high == 1 { 31 } else { 0 };
        let rev = if id == 1 { if high >= 3 && at >= 3 { 3 } else { 0 } } else if at >= 5 && high == 5 { 5 } else if high >= 1 && at >= 1 { 1 } else { 0 };
        let expect = if rev == 1 { "A" } else { "" };
        law(k, rev == 1 || rev == 3, state.found, rc == 0 && pos == end && state.latest == high && state.valid_bytes == end && state.torn == (cut != end) && state.revision == rev && out[..] == expect); k += 1;
    } } }
    for i in log.len { for j in 8 {
        var bad = str(log); bad[i] ^= (1 << j) as u8;
        var state = storage_mvcc::Snapshot { true, 9, 10, 11, true }; var out = str("keep");
        let rc, pos = storage_mvcc::visible_at(bad, "a", 1, state, out);
        let offset = if i < 31 { 0 } else if i < 61 { 31 } else { 61 };
        law(k, false, rc == 0, rc == 2 && pos == offset && state.found && state.revision == 9 && state.latest == 10 && state.valid_bytes == 11 && state.torn && out[..] == "keep"); k += 1;
    } }
}
