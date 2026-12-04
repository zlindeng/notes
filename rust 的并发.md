## 基本用法

- `std::thread::spaw` 用来创建一个新的线程
- 为了让类型可以安全地在多个线程之间传递，必须要实现 `Send`特征，并且它的生命周期超过线程 `'static`
- ` Arc::new(Mutex::new(data))`  用来创建一个可以在多线程中安全修改的共享数据
  - 使用 `lock().unwrap()`访问Menux内部的数据
