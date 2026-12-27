class_name UiStyle
## 界面共用的颜色和字体（规范见 docs/design/art-direction.md）。
## 字体的名字和 assets/fonts/ 里的文件一一对应：SANS 是 sans.tres，SERIF_HEAVY 是 serif_heavy.tres，以此类推。

## 金色：标题、菱形、金边、金字（带透明度的写 Color(GOLD, a)）
const GOLD := Color("ffd98a")

## 多人的八个座位的颜色（第几个座位，固定的；样稿 mockups/versus/colors.png）：头像的圈、名字、牌子的边
const SEATS: Array[Color] = [Color("ff5d5d"), Color("ff9f2e"), Color("ffe14d"), Color("7be04a"), Color("2fd9c4"), Color("4da6ff"),
	Color("a985ff"), Color("ff7fd1")]
## 镜像的紫色（头像的圈、名字后面的"镜像"）
const MIRROR := Color("b56bff")
const MIRROR_TEXT := Color("c9a2ff")

const SANS := preload("res://assets/fonts/sans.tres")
const SANS_MEDIUM := preload("res://assets/fonts/sans_medium.tres")
const SANS_BOLD := preload("res://assets/fonts/sans_bold.tres")
const SERIF := preload("res://assets/fonts/serif.tres")
const SERIF_HEAVY := preload("res://assets/fonts/serif_heavy.tres")
const SERIF_TITLE := preload("res://assets/fonts/serif_title.tres")
