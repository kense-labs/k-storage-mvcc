# 有限域契约验证

- 实现提交 `4174b2a04d61754bcc0c86acc9962a3091ce358e`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为单写入者按严格递增的正修订号提交单键记录，按快照修订读取，区分删除与空值。自定义连续日志带头部和整条 CRC32，尾部不完整只重放完整前缀，损坏报告记录起点且不更新输出。最多 16 MiB，键长 1 至 4096，值至多 1 MiB。不含多键事务、压缩、并发写、fsync 或 etcd 磁盘格式兼容性。
- [独立判据及枚举](model.k) 生成 2016 个观察值，期望为真的有 488 个，为假的有 1528 个。
- 输入边界为三条记录的 92 个截断位置、七个快照修订、两个键，以及完整日志每一位的单独翻转。端到端检查跨 4096 字节边界的随机截断文件重开、三页损坏、删除后重建和最大修订。未证明任意多位损坏可检出或模拟真实掉电。
- 契约文件 SHA-256 为 `23f6f1c646b0bfbc7242c0c52e504d1a2acc162d77aafd408485079a4b480d95`。

## 结果

```text
states: 4031 generated, 2016 distinct, 0 left on queue, depth 2
actions (times enabled): Done=2015 Evaluate=2015
VERDICT: PASS
states: 4033 generated, 2017 distinct, 0 left on queue, depth 2
actions (times enabled): Done=2016 Evaluate=2016
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `rev <= at &&` 改为 `rev < at &&` 后，第 436 号观察值出现反例。预期 1，实际 0，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
