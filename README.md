# k-storage-mvcc

K0668 · 可见性规则 · **v0.2.0** · K `>=0.8.5` · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

单写入者按严格递增的正修订号提交单键记录，按快照修订读取，区分删除与空值。自定义连续日志带头部和整条 CRC32，尾部不完整只重放完整前缀，损坏报告记录起点且不更新输出。最多 16 MiB，键长 1 至 4096，值至多 1 MiB。不含多键事务、压缩、并发写、fsync 或 etcd 磁盘格式兼容性。

## 架构与安装

根门面 [`storage_mvcc.k`](storage_mvcc.k) 暴露公开类型与 API，核心实现隔离在 [`internal/`](internal/) 目录。

在消费项目运行以下命令安装并锁定兼容版本，随后在源码中 `import storage_mvcc;`：

```sh
k add kense-labs/k-storage-mvcc --version "^0.2.0"
k lock
k audit
```

## 本地验证与版本演进

[实现](storage_mvcc.k) · [端到端测试](tests/e2e.k) · [形式化验证与反例](verification/README.md) · [变更日志](CHANGELOG.md)

```sh
k task ci
# 或分步执行：
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
k publish --dry-run
```

验证域：三条记录的 92 个截断位置、七个快照修订、两个键，以及完整日志每一位的单独翻转。端到端检查跨 4096 字节边界的随机截断文件重开、三页损坏、删除后重建和最大修订。未证明任意多位损坏可检出或模拟真实掉电。

[设计](DESIGN.md)、[接口草案](API.md)与[验收规划](ACCEPTANCE.md)保留立项约定；版本演进遵循 [SemVer 2.0.0](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md)。
