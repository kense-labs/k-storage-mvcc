# k-storage-mvcc

K0668 · 可见性规则 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

单写入者按严格递增的正修订号提交单键记录，按快照修订读取，区分删除与空值。自定义连续日志带头部和整条 CRC32，尾部不完整只重放完整前缀，损坏报告记录起点且不更新输出。最多 16 MiB，键长 1 至 4096，值至多 1 MiB。不含多键事务、压缩、并发写、fsync 或 etcd 磁盘格式兼容性。

## 使用与验证

在消费项目运行 `k add kense-labs/k-storage-mvcc` 和 `k lock`，然后在源码中使用 `import storage_mvcc;`。

[实现](storage_mvcc.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

三条记录的 92 个截断位置、七个快照修订、两个键，以及完整日志每一位的单独翻转。端到端检查跨 4096 字节边界的随机截断文件重开、三页损坏、删除后重建和最大修订。未证明任意多位损坏可检出或模拟真实掉电。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
