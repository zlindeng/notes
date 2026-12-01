## 用法一

```go
ids := make([]int64, 0, 8)
	if err := r.WithContext(ctx).
		Model(&entity.CollaborationNodeInstance{}).
		Where("collaboration_process_instance_id && ?", pq.Int64Array{processInstanceID}).
		Where("node_instance_nature = ?", nodeNature).
		Pluck("id", &ids).Error; err != nil {
		return err
	}
```

- model 用来指引用哪个表
- where 是筛选条件
- pluck 把指定列的值扫描到切片里，没有值不会报错 err 是 nil


