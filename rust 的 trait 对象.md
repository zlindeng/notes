## 使用 trait 对象作为返回值

trait 对象的大小是编译器无法确定的，所以返回值不能直接用，需要使用 Box 把数据转移到堆上。

**示例代码**

``` rust
pub fn get_speaker(kind: &str) -> Box<dyn Speakable> {
    match kind {
        "dog" => Box::new(Dog {
                name:  String::from("name"),
                breed: String::from("breed"),
            }),
        "robot" => 
            Box::new(Robot {
                model: String::from(""),
                purpose: String::from(""),
            }),
        _ => panic!("Unknown speaker type"),
    }
}

pub trait Speakable {
    fn speak(&self)->String;
}

pub struct Dog {
    pub name: String,
    pub breed: String,
}

impl Speakable for Dog {
    fn speak(&self) -> String{
        String::from("Woof")
    }
}

pub struct Robot {
    pub model: String,
    pub purpose: String,
}

impl Speakable for Robot {
    fn speak(&self) -> String {
        String::from("Beep boop")
    }
}

// Example usage
pub fn main() {
    let dog_speaker = get_speaker("dog");
    println!("{}", dog_speaker.speak()); // Expected output: Woof

    let robot_speaker = get_speaker("robot");
    println!("{}", robot_speaker.speak()); // Expected output: Beep boop
}

```

## trait 对象作构的字段


Canvas 中定义 trait 对象 shapes 字段

**示例代码**

```rust
// 1. Create the Renderable trait
pub trait Renderable {
    fn render(&self) -> String;
}

// 2. Create the Circle and Rectangle structs
pub struct  Circle {
    pub radius: f64,
}

pub struct  Rectangle {
    pub width: f64,
    pub height: f64,
}

// 3. Implement the trait for Circle and Rectangle

impl Renderable for Circle {
    fn render(&self) -> String {
        format!("Circle with radius {}", self.radius)
    }
}

impl Renderable for Rectangle {
    fn render(&self) -> String {
        format!("Rectangle with width {:0} and height {:0}", self.width, self.height)
    }
}

// 4. Create the Canvas struct
pub struct Canvas {
    pub shapes: Vec<Box<dyn Renderable>>,
}

// 5. Implement the Canvas struct
impl Canvas {
    pub fn new() -> Canvas{
        let shapes = Vec::new();
        Canvas {
            shapes: shapes
        }
    }

    pub fn add_shape(&mut self,shape: Box<dyn Renderable>) {
        self.shapes.push(shape);
    }

    pub fn render_all(&self) -> Vec<String> {
        self.shapes.iter().map(|s| s.render()).collect()
    }
}

// Example usage
pub fn main() {
    let mut canvas = Canvas::new();
    canvas.add_shape(Box::new(Circle { radius: 5.0 }));
    canvas.add_shape(Box::new(Rectangle {
        width: 3.0,
        height: 4.0,
    }));
    let rendered_shapes = canvas.render_all();
    for shape in rendered_shapes {
        println!("{}", shape);
    }
}

```

